# I18n backend that parses a locale's files the first time that locale is used.
# The Simple backend keeps all 124 locales in memory although a small deploy
# uses one or two. I18n::Backend::LazyLoadable can't be used: it takes the
# locale from the start of the file name, and names like "doorkeeper.ca.yml"
# end with it (test/lib/lazy_locale_backend_test.rb checks the convention).
class LazyLocaleBackend < I18n::Backend::Simple
  # rails-i18n ships rules for more locales than it translates.
  RULE_FILES = %r{/rails/(?:pluralization|ordinals|transliteration)/}

  def self.locale_for(path)
    File.basename(path, ".*").split(".").last.to_sym
  end

  def initialize
    super
    @load_lock = Monitor.new
    @loaded_locales = Concurrent::Set.new
  end

  # Each lookup loads its own locale, so there is nothing to do up front.
  def initialized? = true

  def eager_load! = nil

  def reload!
    @load_lock.synchronize do
      @loaded_locales.clear
      @files_by_locale = nil
      super
    end
  end

  def available_locales
    stored = @load_lock.synchronize { translations.keys - files_by_locale.keys }
    files_by_locale.filter_map { |locale, files| locale unless files.all?(RULE_FILES) } | stored
  end

  # Runtime overrides must land on top of the locale's files, not under them.
  def store_translations(locale, ...)
    load_locale(locale)
    super
  end

  private
    def lookup(locale, ...)
      load_locale(locale)
      super
    end

    def load_locale(locale)
      locale = locale.to_sym
      return if @loaded_locales.include?(locale)
      # Loading a file stores its translations, which lands back here.
      return if @load_lock.mon_owned?

      @load_lock.synchronize do
        next if @loaded_locales.include?(locale)

        load_translations(files_by_locale[locale]) if files_by_locale.key?(locale)
        @loaded_locales << locale
      end
    end

    def files_by_locale
      @files_by_locale ||= I18n.load_path.flatten.group_by { |path| self.class.locale_for(path) }
    end
end
