# Automatically enable YJIT as of Ruby 3.3, as it brings very
# sizeable performance improvements.
#
# YJIT keeps compiled code in memory, so memory-constrained deploys can
# set DISABLE_YJIT=true to trade some speed for a smaller footprint.
if defined?(RubyVM::YJIT.enable) && !ActiveModel::Type::Boolean.new.cast(ENV["DISABLE_YJIT"])
  Rails.application.config.after_initialize do
    RubyVM::YJIT.enable
  end
end
