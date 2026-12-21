require "test_helper"

class CityTest < ActiveSupport::TestCase
  test "valid? accepts curated keys only" do
    assert City.valid?("addis_ababa")
    assert City.valid?("taipei")
    assert_not City.valid?("atlantis")
    assert_not City.valid?("Addis Ababa")
    assert_not City.valid?(nil)
    assert_not City.valid?(BookClub::ONLINE_FILTER)
  end

  test "keys are unique" do
    assert_equal City::KEYS.uniq, City::KEYS
  end

  test "name_for follows the current locale" do
    assert_equal "Addis Ababa", City.name_for("addis_ababa")
    I18n.with_locale(:am) { assert_equal "አዲስ አበባ", City.name_for("addis_ababa") }
    I18n.with_locale(:"zh-TW") { assert_equal "台北", City.name_for("taipei") }
    assert_nil City.name_for("atlantis")
    assert_nil City.name_for(nil)
  end

  test "grouped_options groups cities under their country in curated order" do
    groups = City.grouped_options

    assert_equal [ "Ethiopia", "Taiwan" ], groups.map(&:first)
    assert_equal [ "Addis Ababa", "addis_ababa" ], groups.first.last.first
    assert_equal [ "Taipei", "taipei" ], groups.last.last.first
    assert_equal City::KEYS, groups.flat_map { |_, cities| cities.map(&:last) }
  end

  test "maps countries to their cities and back" do
    assert_equal %w[ET TW], City.countries
    assert_includes City.keys_in("TW"), "tainan"
    assert_nil City.keys_in("XX")
    assert_equal "ET", City.country_of("hawassa")
    assert_nil City.country_of("atlantis")
  end
end
