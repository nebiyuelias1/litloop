require "test_helper"

# City names are looked up per locale, and with fallbacks on a missing name
# would silently show in English. Every curated city and country needs its own
# translation in every locale file.
class CityLocaleTest < ActiveSupport::TestCase
  Dir[Rails.root.join("config/locales/*.yml")].each do |file|
    next if File.basename(file).start_with?("devise.")

    test "#{File.basename(file)} translates every curated city and country" do
      locale = YAML.load_file(file).values.first
      missing = City::KEYS.reject { |key| locale.dig("cities", key).present? } +
        City::BY_COUNTRY.keys.reject { |code| locale.dig("countries", code).present? }

      assert_empty missing, "Missing city/country translations in #{File.basename(file)}"
    end
  end
end
