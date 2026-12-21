# The curated list of cities a book club can be tied to. A club stores the
# city's key (book_clubs.city); display names live in the locale files under
# cities.<key>, and country names under countries.<code>.
#
# To add a city: add its key under the right country below and add
# `cities.<key>` to every file in config/locales (a test enforces this).
class City
  BY_COUNTRY = {
    "ET" => %w[
      addis_ababa
      dire_dawa
      bahir_dar
      hawassa
      mekelle
      adama
      gondar
      jimma
      dessie
    ],
    "TW" => %w[
      taipei
      new_taipei
      taoyuan
      taichung
      tainan
      kaohsiung
      hsinchu
    ]
  }.freeze

  KEYS = BY_COUNTRY.values.flatten.freeze

  class << self
    def valid?(key)
      KEYS.include?(key)
    end

    def name_for(key)
      I18n.t("cities.#{key}") if valid?(key)
    end

    def countries
      BY_COUNTRY.keys
    end

    # The city keys of a country code, or nil for an unknown code.
    def keys_in(code)
      BY_COUNTRY[code]
    end

    def country_of(key)
      BY_COUNTRY.find { |_code, keys| keys.include?(key) }&.first
    end

    # [[country name, [[city name, key], ...]], ...] for a grouped <select>.
    # Order is the curated order above, not alphabetical, so the biggest city
    # in each country leads.
    def grouped_options
      BY_COUNTRY.map do |code, keys|
        [ I18n.t("countries.#{code}"), keys.map { |key| [ name_for(key), key ] } ]
      end
    end
  end
end
