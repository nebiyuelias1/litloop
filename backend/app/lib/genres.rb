# frozen_string_literal: true

# The genres LitLoop files books under, and the rules that turn the free-text
# categories from Google Books, Open Library and the catalogue CSV into them.
#
# Genres are ordinary tags (tags.name); this list says which tags are genres.
# Importers can't add to it: to add or split a genre, change the list here and
# map the stored categories again.
module Genres
  Genre = Data.define(:key, :name, :group, :pattern)

  MAX_PER_BOOK = 3
  LONG_LIST = 15

  # "Fiction" in Amharic. Plurals change the last letter (ልብ ወለድ, ልብ ወለዶች).
  AMHARIC_FICTION = /ል(?:ቦ|ብ ?ወ)ለ[ድዶ]/

  # In matching order. Each match is cut out of the category before the next
  # genre is tried, so specific genres go first: "Science fiction" must not
  # also count as Science, nor የሕይወት ታሪክ (biography) as ታሪክ (history).
  #
  # Subjects include people's names, so match whole words: "church" must not
  # match Churchill.
  ALL = [
    [ :science_fiction_fantasy, "Science Fiction & Fantasy", :fiction, /science[- ]fiction|\bsci-fi\b|\bfantasy\b|\bdystopia\w*/i ],
    # "Fiction / Romance / Historical" and "Historical romance" are Romance too,
    # so only "historical" is cut from those.
    [ :historical_fiction, "Historical Fiction", :fiction,
      /\bhistorical (fiction|novels?)\b|\bhistorical(?= romance)|\bfiction\b[^|]*\K\bhistorical\b|ታሪካዊ #{AMHARIC_FICTION}/i ],
    [ :mystery_thriller, "Mystery & Thriller", :fiction, /\bmyster(y|ies)\b|\bsuspense\b|\bthrillers?\b|\bdetectives?\b|crime fiction/i ],
    [ :romance, "Romance", :fiction, /\bromances?\b(?! language)|\blove stor(y|ies)\b/i ],
    [ :short_stories, "Short Stories", :fiction, /\bshort stor(y|ies)\b|(አጫጭር|አጭር) #{AMHARIC_FICTION}/i ],
    [ :poetry, "Poetry", :other, /\bpoetry\b|\bpoems?\b|ግጥ[ምሞ]/i ],
    [ :drama, "Drama", :other, /\bdrama\b|\bplays\b|\btheat(er|re)s?\b|ተውኔ[ትቶ]|ቴአትር|ቲያትር/i ],
    [ :childrens, "Children's", :other,
      /\bchildren['’]?s\b|\bchildren books\b|\bfor children\b|\Achildren\z|\bjuvenile\b(?! (delinquen|court|justice|offend|detention|correction))|ልጆች|ተረ[ትቶ]/i ],
    [ :biography_memoir, "Biography & Memoir", :nonfiction, /\b(auto)?biograph\w*|\bmemoirs?\b|የ?[ሕህ]ይወት ታሪ[ክኮ]|ግለ ?ታሪ[ክኮ]/i ],
    [ :religion_spirituality, "Religion & Spirituality", :nonfiction,
      /\brelig\w*|\bspirit\w*|\bspritual|\borthodox\b|\bchristian(s|ity)?\b|\bchurch(es)?\b|\bislam\w*|\bbible\b|\bprayer\w*|\btheolog\w*|\bsaints\b|ኢስላማዊ|[ሃሀ]ይማኖ[ትቶ]|መንፈሳዊ/i ],
    [ :self_help, "Self-Help", :nonfiction, /\bself[- ]?help\b|personal growth|self-actualization|self-realization|conduct of life|\bsuccess\b/i ],
    [ :psychology, "Psychology", :nonfiction, /\bpsycholog\w*|\bcounsel\w*|[ሥስ]ነ ?ልቦና|ሳይኮሎጂ/i ],
    [ :philosophy, "Philosophy", :nonfiction, /\bphilosoph\w*|\bmetaphysics\b|ፍልስፍና/i ],
    [ :politics_society, "Politics & Society", :nonfiction, /\b(geo)?politic\w*( science)?|social sciences?|\bsociolog\w*|\bsociety\b|ፖለቲካ/i ],
    [ :business, "Business", :nonfiction, /\bbusiness\w*|econom\w*|\bmanagement\b|\bfinance\b/i ],
    [ :health, "Health", :nonfiction, /\bhealth\b|\b(bio)?medic(al|in|at)\w*|\bfitness\b/i ],
    [ :science_technology, "Science & Technology", :nonfiction,
      /natural history|\bscience\b|technolog\w*|\bcomputer\w*|\bmathemat\w*|\b(astro|bio|geo)?physics\b|\bcosmology\b/i ],
    [ :history, "History", :nonfiction, /\bhistory\b|\bhistorical\b|ታሪክ/i ],
    [ :law, "Law", :nonfiction, /\blaws?\b|[ሕህ][ግጎ]/i ],
    [ :language_education, "Language & Education", :nonfiction, /\blanguages?\b|\bgrammar\w*|\bdictionar\w*|\beducat\w*/i ],
    [ :food_travel, "Food & Travel", :nonfiction, /\bcook(ing|ery|books?)\b|\bfoods?\b|\btravel\w*/i ],
    [ :fiction, "Fiction", :fiction, /fiction|\bnovels?\b|#{AMHARIC_FICTION}/i ]
  ].map { |key, name, group, pattern| Genre.new(key:, name:, group:, pattern:) }.freeze

  NAMES = ALL.map(&:name).freeze
  BY_NAME = ALL.index_by(&:name).freeze
  FICTION = BY_NAME.fetch("Fiction")

  # Not about the book's genre, though some contain genre words.
  NOISE = /
    collectibles | large\ type\ books | new\ york\ times[^|\/\n]* | nyt:[^|\/\n]* | award(?![-\ ]winning)[^|\/\n]*
  /ix

  # Says which side a book is on, not which genre.
  NONFICTION = /\bnon[-–\s]*fiction\b/i

  # Mereb's broad shelves, when a narrower one follows.
  BROAD_SHELF = /(fiction and fantasy|psychology, philosophy and counseling)\|(?=.)/i

  # What one category says: the genres it mentions and the side it is on
  # (:fiction, :nonfiction or nil).
  Vote = Data.define(:genres, :side)

  def self.[](name) = BY_NAME[name]

  # Genre names for a book's raw categories, best supported first, at most
  # MAX_PER_BOOK. Empty when nothing says what the book is.
  #
  # Every category votes for the genres it mentions. Open Library lists dozens
  # of subjects per book, with strays (a novel's film under "Drama", its setting
  # under "History"), so a genre has to hold its own against the others.
  def self.for(categories)
    categories = split(categories)
    votes = categories.map { |category| vote(category) }

    counts = drop_other_side(votes.flat_map(&:genres).tally, votes.map(&:side).tally)
    counts = drop_weak(counts, long_list: categories.size > LONG_LIST)
    # General fiction says nothing more next to a specific kind.
    counts = counts.except(FICTION) if counts.size > 1

    counts.sort_by.with_index { |(_, count), index| [ -count, index ] }.first(MAX_PER_BOOK).map { |genre, _| genre.name }
  end

  # The catalogue CSV joins a book's categories with "|". Mereb's use it too,
  # but as a path to one shelf: "Books|History|Military".
  def self.split(categories)
    Array(categories).flat_map do |category|
      category = category.to_s.strip.gsub(/\s*\|\s*/, "|")
      category.start_with?("Books|") ? [ category ] : category.split("|")
    end
  end
  private_class_method :split

  # A book is fiction or it isn't: keep whichever side more categories are on
  # (fiction on a tie, since novels are filed under their topics too).
  def self.drop_other_side(counts, sides)
    fiction = sides.fetch(:fiction, 0)
    return counts if fiction.zero?

    dropped = fiction >= sides.fetch(:nonfiction, 0) ? :nonfiction : :fiction
    counts.reject { |genre, count| genre.group == dropped || (genre.key == :drama && count < counts.fetch(FICTION, 0)) }
  end
  private_class_method :drop_other_side

  # Specific genres with at most half the votes of the leading one are strays,
  # and so is a single vote in a long list.
  def self.drop_weak(counts, long_list:)
    strongest = counts.except(FICTION).values.max.to_i
    counts.select { |genre, count| genre == FICTION || (count * 2 > strongest && !(long_list && count == 1)) }
  end
  private_class_method :drop_weak

  def self.vote(category)
    # Open Library's tags use underscores, which would hide word boundaries.
    text = category.tr("_", " ").gsub(NOISE, " ").squish
    genres = genres_in(text.sub(BROAD_SHELF, "")).presence || genres_in(text)
    groups = genres.map(&:group)

    side = if text.match?(NONFICTION) then :nonfiction
    elsif groups.include?(:fiction) then :fiction
    elsif groups.include?(:nonfiction) then :nonfiction
    end
    Vote.new(genres:, side:)
  end
  private_class_method :vote

  def self.genres_in(text)
    # "Fiction and Fantasy" is Mereb's shelf for any fiction.
    text = text.gsub(NONFICTION, " ").sub(/fiction and fantasy(?=\||\z)/i, "fiction").squish
    ALL.select { |genre| text.gsub!(genre.pattern, " ") }
  end
  private_class_method :genres_in
end
