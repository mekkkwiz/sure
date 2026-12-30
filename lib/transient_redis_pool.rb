# Closes Sidekiq's Redis connection as soon as each use ends. redis-client sends
# a TCP keepalive every 15s on an open connection, so in sleep mode a single
# visit to a page that reads Sidekiq would otherwise keep the host awake until
# the next restart. The client reconnects by itself on the next call.
module TransientRedisPool
  module Release
    def with(options = {})
      super do |conn|
        yield conn
      ensure
        conn.close
      end
    end
    alias_method :then, :with
  end

  def create(...)
    super.extend(Release)
  end

  def self.install!
    Sidekiq::RedisConnection.singleton_class.prepend(self)
  end
end
