# Opt-in mode for single-process hosts that suspend idle containers (e.g.
# Railway serverless). With SURE_SLEEP_MODE=true the web process keeps no
# persistent connection to Redis: jobs run in-process on ActiveJob's async
# adapter, the cache lives in memory, Action Cable broadcasts in-process, and
# scheduled jobs are run by an external cron via `bin/rails sure:sleep_mode:tick`
# (see docs/hosting/railway-sleep-mode.md). Redis client connections send a TCP
# keepalive every 15s, which is enough to stop the host from ever sleeping.
module SleepMode
  def self.enabled?
    ENV["SURE_SLEEP_MODE"] == "true"
  end
end
