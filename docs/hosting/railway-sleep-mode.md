# Sleep mode (Railway serverless and other idle-suspending hosts)

Hosts like Railway's serverless mode suspend a container after it has sent no
outbound traffic for several minutes. A normal Sure deployment never goes
quiet: Sidekiq polls Redis, and every Redis client connection sends a TCP
keepalive every 15 seconds. So the web service, and with it Redis, runs and
bills around the clock.

Sleep mode removes every persistent Redis connection from the web process so
it can sleep between requests, and moves the recurring jobs to an external
cron. It is opt-in and changes nothing unless `SURE_SLEEP_MODE=true` is set.

## What changes

| | Default | `SURE_SLEEP_MODE=true` |
|---|---|---|
| Background jobs | Sidekiq (Redis) | ActiveJob async adapter, in the web process |
| Recurring jobs | sidekiq-cron | `bin/rails sure:sleep_mode:tick`, run by an external cron |
| Rails cache | Redis (when `REDIS_URL` is set) | In memory, 64 MB |
| Action Cable | Redis | In process |
| Redis check on every page | `Redis#ping` | Skipped |

Jobs a request enqueues, such as the balance sync after a transaction is
created through the web UI, the API or MCP, still run right away, in a
background thread of the web process.

## Trade-offs

- **No retries and no durability.** A job that fails is logged and dropped,
  and jobs still queued or running when the container is redeployed, crashes
  or is suspended are lost. Delayed jobs (`set(wait:)`, used by some provider
  follow-up syncs and polls) live only in memory. The next scheduled sync
  normally picks the work back up.
- **Single process only.** Jobs and cache are per process, so don't combine
  sleep mode with `WEB_CONCURRENCY` > 1 or several replicas.
- **Recurring jobs run once per tick.** Jobs scheduled more often than the
  tick interval (for example `process_financekit_inbox`, every 5 minutes) run
  once per tick instead.
- **Cold starts.** The first request after the service sleeps waits for Rails
  to boot, typically 20–30 seconds.
- **Admin pages that read Sidekiq** (`/sidekiq`, system health, the background
  job console) and the admin market data reset need Redis and Sidekiq, and
  won't work without them.

## Railway setup

1. On the Sure web service, set:
   - `SURE_SLEEP_MODE=true`
   - `SIDEKIQ_EMBEDDED=false` (or remove it)
   - Enable **Serverless** in the service settings.
2. Add a second service from the same repository or image for the scheduler:
   - Copy the database variables (`DB_HOST`, `DB_PORT`, `POSTGRES_*`),
     `SECRET_KEY_BASE`, `SELF_HOSTED` and `SURE_SLEEP_MODE=true` from the web
     service. Copy any provider or AI variables your jobs need.
   - Custom start command: `bin/rails sure:sleep_mode:tick`
   - Cron schedule: `0 * * * *`
   - The service needs no public domain.
3. Redeploy the web service. Once nothing else uses it, the Redis service can
   be removed or set to serverless as well.

The tick runs every job whose cron fired within the last hour, including the
auto-sync and market data schedules from **Settings → Self-hosting**, then
exits. To tick on another interval, set `SURE_SLEEP_MODE_TICK_SECONDS` on the
scheduler service to the same interval in seconds (for example `900` with a
`*/15 * * * *` schedule). The task exits non-zero when any job failed, so a
failed run shows in Railway's cron history.

## Other hosts

Any host works the same way: set `SURE_SLEEP_MODE=true` on the web process
and run `bin/rails sure:sleep_mode:tick` from cron with the same environment.
