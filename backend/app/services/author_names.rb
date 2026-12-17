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

  # Catalogue's list of names -> an author string that .parse splits again.
  def self.join(names)
    Array(names).join(" & ")
  end

  # True when b looks like a spelling fix of a, not another person: the same
  # apart from accents and punctuation, or one or two letters off.
  def self.respelled?(a, b)
    a, b = [ a, b ].map { |name| Books::DuplicateMatcher.normalize(name) }
    return false if a.blank? || b.blank?

    DidYouMean::Levenshtein.distance(a, b) <= [ 2, [ a.length, b.length ].min / 5 ].min
  end

  # True when two author strings share a person, give or take a typo.
  def self.overlap?(a, b)
    parse(a).product(parse(b)).any? do |one, other|
      respelled?(one, other) ||
        [ one, other ].map { |name| " #{Books::DuplicateMatcher.normalize(name)} " }.then { |x, y| x.include?(y) || y.include?(x) }
    end
  end
end
