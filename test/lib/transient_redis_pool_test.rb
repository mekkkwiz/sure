require "test_helper"

class TransientRedisPoolTest < ActiveSupport::TestCase
  FakeConnection = Struct.new(:closed) do
    def close = self.closed = true
  end

  setup do
    @conn = FakeConnection.new(false)
    conn = @conn
    factory = Module.new { define_singleton_method(:create) { |*| ConnectionPool.new(size: 1) { conn } } }
    factory.singleton_class.prepend(TransientRedisPool)
    @pool = factory.create
  end

  test "closes the connection after use and returns the block's value" do
    open_during_use = nil
    result = @pool.with { |conn| open_during_use = !conn.closed; :done }

    assert_equal :done, result
    assert open_during_use
    assert @conn.closed
  end

  test "closes the connection when the block raises" do
    assert_raises(RuntimeError) { @pool.with { raise "boom" } }

    assert @conn.closed
  end
end
