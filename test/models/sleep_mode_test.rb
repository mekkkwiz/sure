require "test_helper"

class SleepModeTest < ActiveSupport::TestCase
  test "enabled? reads SURE_SLEEP_MODE" do
    with_env_overrides("SURE_SLEEP_MODE" => "true") { assert SleepMode.enabled? }
    with_env_overrides("SURE_SLEEP_MODE" => nil) { assert_not SleepMode.enabled? }
  end

  test "Settings schedules are not written to sidekiq-cron" do
    SleepMode.stubs(:enabled?).returns(true)
    Setting.stubs(:auto_sync_enabled?).returns(true)
    Sidekiq::Cron::Job.expects(:create).never
    Sidekiq::Cron::Job.expects(:find).never

    AutoSyncScheduler.sync!
  end

  test "background job health reports healthy without touching Sidekiq" do
    SleepMode.stubs(:enabled?).returns(true)
    Sidekiq::ProcessSet.expects(:new).never
    Sidekiq::WorkSet.expects(:new).never

    assert BackgroundJobHealth.healthy?
    assert_not BackgroundJobHealth.one_ai_thread?
    assert_not BackgroundJobHealth.ai_job_running?
  end

  test "chat runs skip the Redis chat flag" do
    SleepMode.stubs(:enabled?).returns(true)
    Sidekiq.expects(:redis).never

    assert_equal :done, ChatReservation.while_chat_runs { :done }
  end

  test "installation usage claims use the Rails cache instead of Sidekiq Redis" do
    SleepMode.stubs(:enabled?).returns(true)
    Rails.stubs(:cache).returns(ActiveSupport::Cache::MemoryStore.new)
    Sidekiq.expects(:redis).never

    assert Usage.send(:claim, "mcp_call_served_daily", "daily-id")
    assert_not Usage.send(:claim, "mcp_call_served_daily", "daily-id")
  end

  test "the Redis check passes without connecting" do
    SleepMode.stubs(:enabled?).returns(true)
    Redis.expects(:new).never

    assert ApplicationController.new.send(:redis_connected?)
  end
end
