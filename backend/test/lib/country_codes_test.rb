require "test_helper"

class CountryCodesTest < ActiveSupport::TestCase
  test "converts between names and codes" do
    assert_equal "ET", CountryCodes.code_for("Ethiopia")
    assert_equal "GB", CountryCodes.code_for(" UK ")
    assert_nil CountryCodes.code_for("Atlantis")
    assert_equal "Ethiopia", CountryCodes.name_for("ET")
    assert_nil CountryCodes.name_for("et")
  end

  test "includes the smallest countries" do
    assert_equal %w[LC KN VC VA],
      [ "Saint Lucia", "Saint Kitts and Nevis", "Saint Vincent and the Grenadines", "Vatican City" ].map { |name| CountryCodes.code_for(name) }
  end

  test "builds flag emoji from codes" do
    assert_equal "🇪🇹", CountryCodes.flag_for("ET")
    assert_nil CountryCodes.flag_for("Ethiopia")
  end

  test "every country has a continent" do
    assert_empty CountryCodes::CODES.reject { |code| CountryCodes.region_for(code) }
    assert_equal "Europe", CountryCodes.region_for("RO")
    assert_equal "Africa", CountryCodes.region_for("ET")
  end

  test "select options are labelled with flag and name, sorted by name" do
    options = CountryCodes.select_options
    assert_includes options, [ "🇪🇹 Ethiopia", "ET" ]
    assert_equal "AF", options.first.last
    assert_equal CountryCodes::CODES.size, options.size
  end
end
