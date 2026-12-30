require "test_helper"

class SleepModeBootTest < ActiveSupport::TestCase
  test "sleep mode closes idle database connections early and waits for a waking database" do
    config = with_env_overrides("SURE_SLEEP_MODE" => "true") { database_config }

    assert_equal 30, config["idle_timeout"]
    assert_equal 16, config["connection_retries"]
    assert_equal 15, config["retry_deadline"]
  end

  test "database connections keep the Rails defaults without sleep mode" do
    config = with_env_overrides("SURE_SLEEP_MODE" => nil) { database_config }

    assert_empty config.slice("idle_timeout", "connection_retries", "retry_deadline")
  end

  private
    def database_config
      ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/database.yml")).fetch("production")
    end
end
