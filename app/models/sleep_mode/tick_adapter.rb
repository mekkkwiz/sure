# Runs jobs inline during a scheduler tick so nested `perform_later` calls
# finish before the cron process exits. Delayed jobs are dropped: the process
# is about to exit, and running them now would turn self-rescheduling poll
# jobs into an endless loop. The next tick's scheduled jobs pick the work up.
class SleepMode::TickAdapter < ActiveJob::QueueAdapters::InlineAdapter
  def enqueue_at(job, timestamp)
    Rails.logger.info("[SleepMode] Dropped delayed #{job.class.name} (due #{Time.at(timestamp).utc.iso8601}); the next tick covers it")
    nil
  end
end
