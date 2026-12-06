# Splits a book's free-text author string into people.
#
# Only unambiguous separators split: " & ", " and ", " እና ". Commas never do:
# catalogues use them for credentials ("Gabor Maté, MD", "ዶ/ር ..., ፒኤችዲ") and
# for one person in two scripts ("al-Ṭayyib Ṣāliḥ, Tayeb Salih"). Admins fix
# the rest by hand.
module AuthorNames
  SEPARATOR = /\s+(?:&|and|እና)\s+/i

  def self.parse(string)
    text = CGI.unescapeHTML(string.to_s).squish
    return [] if text.blank? || text == Book::UNKNOWN_AUTHOR

    text.split(SEPARATOR).map(&:squish).reject(&:blank?).uniq { |name| Author.normalize(name) }
  end
end
