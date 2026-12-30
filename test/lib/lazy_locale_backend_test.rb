require "test_helper"

class LazyLocaleBackendTest < ActiveSupport::TestCase
  setup { @backend = LazyLocaleBackend.new }

  # The backend finds a locale's files by name, so a file named otherwise would
  # silently lose its translations in sleep mode.
  test "every file in the load path is named after the one locale it holds" do
    misnamed = I18n.load_path.flatten.reject do |path|
      @backend.send(:load_file, path).keys.map(&:to_sym) == [ LazyLocaleBackend.locale_for(path) ]
    end

    assert_empty misnamed
  end

  test "offers the same locales as the default backend without loading any" do
    assert_equal I18n::Backend::Simple.new.available_locales.sort, @backend.available_locales.sort
    assert_empty loaded_locales
  end

  test "loads only the locale that is looked up" do
    assert_equal "Monday", @backend.translate(:en, "date.day_names")[1]
    assert_equal [ :en ], loaded_locales

    assert_equal "Montag", @backend.translate(:de, "date.day_names")[1]
    assert_equal [ :de, :en ], loaded_locales.sort
  end

  test "stored translations override the locale's files" do
    @backend.store_translations(:en, date: { order: [ :custom ] })

    assert_equal [ :custom ], @backend.translate(:en, "date.order")
    assert_equal "Monday", @backend.translate(:en, "date.day_names")[1]
  end

  test "concurrent first lookups all see the full locale" do
    names = 8.times.map { Thread.new { @backend.translate(:fr, "date.day_names")[1] } }.map(&:value)

    assert_equal [ "lundi" ], names.uniq
  end

  test "reload! drops loaded locales" do
    @backend.translate(:en, "date.day_names")
    @backend.reload!

    assert_empty loaded_locales
    assert_equal "Monday", @backend.translate(:en, "date.day_names")[1]
  end

  private
    def loaded_locales
      @backend.send(:translations).select { |_, data| data.any? }.keys
    end
end
