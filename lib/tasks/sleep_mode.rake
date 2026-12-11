namespace :sure do
  namespace :sleep_mode do
    desc "Run the scheduled jobs due since the last tick (SURE_SLEEP_MODE; run from an external cron)"
    task tick: :environment do
      abort "SURE_SLEEP_MODE is not set to true; Sidekiq runs the schedule" unless SleepMode.enabled?

      scheduler = SleepMode::Scheduler.new
      due = scheduler.due_entries.map(&:name)
      puts "[SleepMode] Due: #{due.any? ? due.join(', ') : 'nothing'}"

      ran = scheduler.run!
      failed = due - ran
      puts "[SleepMode] Ran #{ran.size}, failed #{failed.size}#{": #{failed.join(', ')}" if failed.any?}"
      exit 1 if failed.any?
    end
  end
end
