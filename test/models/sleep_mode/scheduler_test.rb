require "test_helper"

class SleepMode::SchedulerTest < ActiveSupport::TestCase
  class RecordingJob < ApplicationJob
    cattr_accessor :calls, default: []

    def perform(*args)
      calls << args
    end
  end

  class NestedJob < ApplicationJob
    def perform
      RecordingJob.perform_later("nested")
      RecordingJob.set(wait: 1.hour).perform_later("delayed")
    end
  end

  class FailingJob < ApplicationJob
    def perform
      raise "boom"
    end
  end

  Entry = SleepMode::Scheduler::Entry

  setup do
    RecordingJob.calls = []
    @now = Time.utc(2026, 12, 11, 4, 0, 30)
  end

  test "an entry is due when its cron fired within the window" do
    hourly = Entry.new(name: "hourly", cron: "0 * * * *", job_class: RecordingJob.name, args: [])
    daily_earlier = Entry.new(name: "daily_earlier", cron: "0 2 * * *", job_class: RecordingJob.name, args: [])
    every_five = Entry.new(name: "every_five", cron: "*/5 * * * *", job_class: RecordingJob.name, args: [])

    scheduler = SleepMode::Scheduler.new(now: @now, window: 1.hour, entries: [ hourly, daily_earlier, every_five ])

    assert_equal %w[hourly every_five], scheduler.due_entries.map(&:name)
  end

  test "a daily job in its own timezone is due only in the tick after it fires" do
    entry = Entry.new(name: "sync_all", cron: "22 9 * * * Asia/Bangkok", job_class: RecordingJob.name, args: [])

    first_tick = SleepMode::Scheduler.new(now: Time.utc(2026, 12, 11, 3, 0), window: 1.hour, entries: [ entry ])
    next_tick = SleepMode::Scheduler.new(now: Time.utc(2026, 12, 11, 4, 0), window: 1.hour, entries: [ entry ])

    assert_equal [ "sync_all" ], first_tick.due_entries.map(&:name)
    assert_empty next_tick.due_entries
  end

  test "invalid crons are skipped" do
    entry = Entry.new(name: "broken", cron: "not a cron", job_class: RecordingJob.name, args: [])

    assert_empty SleepMode::Scheduler.new(now: @now, entries: [ entry ]).due_entries
  end

  test "run! runs due jobs with their args, runs nested jobs inline and drops delayed ones" do
    entries = [
      Entry.new(name: "with_args", cron: "0 * * * *", job_class: RecordingJob.name, args: [ { "mode" => "full" } ]),
      Entry.new(name: "nested", cron: "0 * * * *", job_class: NestedJob.name, args: [])
    ]

    ran = SleepMode::Scheduler.new(now: @now, window: 1.hour, entries: entries).run!

    assert_equal %w[with_args nested], ran
    assert_equal [ [ { "mode" => "full" } ], [ "nested" ] ], RecordingJob.calls
  end

  test "run! keeps going after a job fails and restores the queue adapter" do
    adapter = ActiveJob::Base.queue_adapter
    entries = [
      Entry.new(name: "failing", cron: "0 * * * *", job_class: FailingJob.name, args: []),
      Entry.new(name: "after", cron: "0 * * * *", job_class: RecordingJob.name, args: [])
    ]

    ran = SleepMode::Scheduler.new(now: @now, window: 1.hour, entries: entries).run!

    assert_equal [ "after" ], ran
    assert_same adapter, ActiveJob::Base.queue_adapter
  end

  test "entries include config/schedule.yml and enabled Settings schedules" do
    Setting.stubs(:auto_sync_enabled?).returns(true)
    Setting.stubs(:auto_sync_time).returns("02:22")
    Setting.stubs(:auto_sync_timezone).returns("UTC")
    Setting.stubs(:market_data_sync_enabled?).returns(false)

    entries = SleepMode::Scheduler.new(now: @now).entries.index_by(&:name)

    assert_equal "SyncCleanerJob", entries.fetch("clean_syncs").job_class
    assert_equal "22 2 * * * Etc/UTC", entries.fetch(AutoSyncScheduler::JOB_NAME).cron
    assert_not entries.key?(MarketDataScheduler::JOB_NAME)
  end

  test "Hash args from a Settings schedule are passed as one argument" do
    Setting.stubs(:auto_sync_enabled?).returns(false)
    Setting.stubs(:market_data_sync_enabled?).returns(true)
    Setting.stubs(:market_data_sync_time).returns("22:00")
    Setting.stubs(:market_data_sync_timezone).returns("UTC")

    entry = SleepMode::Scheduler.new(now: @now).entries.find { |e| e.name == MarketDataScheduler::JOB_NAME }

    assert_equal [ { mode: "full", clear_cache: false } ], entry.args
  end
end
