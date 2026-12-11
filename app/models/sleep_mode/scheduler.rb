# Stand-in for sidekiq-cron while SleepMode is on. An external cron (Railway
# Cron, system cron) runs `bin/rails sure:sleep_mode:tick` on a fixed interval;
# each tick runs every job from config/schedule.yml and the Settings-driven
# schedules (AutoSyncScheduler, MarketDataScheduler) whose cron fired within
# the last `window`. Jobs with a finer cron than the tick interval run once
# per tick.
class SleepMode::Scheduler
  DEFAULT_WINDOW = 1.hour

  Entry = Data.define(:name, :cron, :job_class, :args)

  def self.window
    seconds = Integer(ENV.fetch("SURE_SLEEP_MODE_TICK_SECONDS", DEFAULT_WINDOW.to_i), exception: false)
    seconds&.positive? ? seconds.seconds : DEFAULT_WINDOW
  end

  def initialize(now: Time.current, window: self.class.window, entries: nil)
    @now = now
    @window = window
    @entries = entries
  end

  def entries
    @entries ||= static_entries + dynamic_entries
  end

  def due_entries
    entries.select { |entry| due?(entry) }
  end

  # Returns the names of the jobs that ran without raising.
  def run!
    previous_adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = SleepMode::TickAdapter.new

    due_entries.filter_map do |entry|
      Rails.logger.info("[SleepMode] Running #{entry.name} (#{entry.job_class})")
      entry.job_class.constantize.perform_now(*entry.args)
      entry.name
    rescue StandardError => e
      Rails.logger.error("[SleepMode] #{entry.name} failed: #{e.class}: #{e.message}")
      nil
    end
  ensure
    ActiveJob::Base.queue_adapter = previous_adapter
  end

  private
    attr_reader :now, :window

    def due?(entry)
      cron = Fugit.parse_cron(entry.cron)
      unless cron
        Rails.logger.error("[SleepMode] Invalid cron for #{entry.name}: #{entry.cron}")
        return false
      end

      last_fire = cron.previous_time(now + 1.second).to_t
      last_fire > now - window && last_fire <= now
    end

    def static_entries
      schedule = YAML.safe_load_file(Rails.root.join("config/schedule.yml")) || {}
      schedule.map do |name, attrs|
        Entry.new(name: name, cron: attrs.fetch("cron"), job_class: attrs.fetch("class"), args: job_args(attrs["args"]))
      end
    end

    def dynamic_entries
      [ AutoSyncScheduler, MarketDataScheduler ].filter_map do |scheduler|
        attrs = scheduler.scheduled_job_attributes
        next unless attrs

        Entry.new(name: attrs[:name], cron: attrs[:cron], job_class: attrs[:class], args: job_args(attrs[:args]))
      rescue StandardError => e
        Rails.logger.error("[SleepMode] Could not read #{scheduler.name} schedule: #{e.class}: #{e.message}")
        nil
      end
    end

    # sidekiq-cron passes a Hash as a single argument and an Array as the
    # argument list.
    def job_args(args)
      case args
      when nil then []
      when Array then args
      else [ args ]
      end
    end
end
