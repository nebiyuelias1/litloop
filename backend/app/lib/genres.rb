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

  # In matching order. Each match is cut out of the category before the next
  # genre is tried, so specific genres go first: "Science fiction" must not
  # also count as Science, nor የሕይወት ታሪክ (biography) as ታሪክ (history).
  ALL = [
    [ :science_fiction_fantasy, "Science Fiction & Fantasy", :fiction, /science[- ]fiction|sci-fi|fantasy|dystopia\w*/i ],
    [ :historical_fiction, "Historical Fiction", :fiction, /historical fiction|fiction, historical|fiction \/ historical/i ],
    [ :mystery_thriller, "Mystery & Thriller", :fiction, /myster(y|ies)|suspense|thrillers?|detective|crime fiction/i ],
    [ :romance, "Romance", :fiction, /romance(?! language)|love stor(y|ies)/i ],
    [ :short_stories, "Short Stories", :fiction, /short stor(y|ies)|አጫጭር ልቦለድ|አጭር ልቦለድ/i ],
    [ :poetry, "Poetry", :other, /poetry|poems|ግጥም/i ],
    [ :drama, "Drama", :other, /\bdrama\b|\bplays\b|theat(er|re)|ተውኔት|ቴአትር|ቲያትር/i ],
    [ :childrens, "Children's", :other, /children['’]?s|children books|for children|\Achildren\z|juvenile|ልጆች|ተረት/i ],
    [ :biography_memoir, "Biography & Memoir", :nonfiction, /(auto)?biograph\w*|memoirs?|የሕይወት ታሪክ|የህይወት ታሪክ/i ],
    [ :religion_spirituality, "Religion & Spirituality", :nonfiction,
      /relig\w*|spirit\w*|spritual|orthodox|christian\w*|church|islam\w*|bible|prayer\w*|theolog\w*|\bsaints\b|ኢስላማዊ|ሃይማኖት|መንፈሳዊ/i ],
    [ :self_help, "Self-Help", :nonfiction, /self[- ]?help|personal growth|self-actualization|self-realization|conduct of life|success/i ],
    [ :psychology, "Psychology", :nonfiction, /psycholog\w*|counsel\w*|ሥነልቦና|ስነልቦና|ሥነ ልቦና|ስነ ልቦና/i ],
    [ :philosophy, "Philosophy", :nonfiction, /philosoph\w*|ፍልስፍና/i ],
    [ :politics_society, "Politics & Society", :nonfiction, /politic\w*( science)?|social sciences?|sociolog\w*|society|ፖለቲካ/i ],
    [ :business, "Business", :nonfiction, /business|econom\w*|management|finance/i ],
    [ :health, "Health", :nonfiction, /health|medic\w*|fitness/i ],
    [ :science_technology, "Science & Technology", :nonfiction, /natural history|\bscience\b|technolog\w*|computer\w*|mathemat\w*|physics|cosmology/i ],
    [ :history, "History", :nonfiction, /\bhistory|historical|ታሪክ/i ],
    [ :law, "Law", :nonfiction, /\blaws?\b|ሕግ/i ],
    [ :language_education, "Language & Education", :nonfiction, /language|grammar|dictionar\w*|educat\w*/i ],
    [ :food_travel, "Food & Travel", :nonfiction, /cook\w*|food|travel/i ],
    [ :fiction, "Fiction", :fiction, /fiction|\bnovels?\b|ልቦለድ|ልብወለድ|ልብ ወለድ/i ]
  ].map { |key, name, group, pattern| Genre.new(key:, name:, group:, pattern:) }.freeze

  NAMES = ALL.map(&:name).freeze
  BY_NAME = ALL.index_by(&:name).freeze
  FICTION = BY_NAME.fetch("Fiction")

  # Not about the book's genre, though some contain genre words.
  NOISE = /
    non-?fiction | collectibles | large type books | new york times.* | nyt:.* | award.* |
    # Mereb's broad shelves, when a narrower one follows
    fiction\ and\ fantasy\|(?=.) | psychology,\ philosophy\ and\ counseling\|(?=.)
  /ix

  def self.[](name) = BY_NAME[name]

  # Genre names for a book's raw categories, best supported first, at most
  # MAX_PER_BOOK. Empty when nothing says what the book is.
  #
  # Every category votes for the genres it mentions. Open Library lists dozens
  # of subjects per book, with strays (a novel's film under "Drama", its setting
  # under "History"), so a genre has to hold its own against the others.
  def self.for(categories)
    categories = Array(categories)
    votes = Hash.new(0)
    categories.each { |category| matches(category).each { |genre| votes[genre] += 1 } }

    votes = drop_other_side(votes)
    votes = drop_weak(votes, long_list: categories.size > LONG_LIST)
    # General fiction says nothing more next to a specific kind.
    votes = votes.except(FICTION) if votes.size > 1

    votes.sort_by.with_index { |(_, count), index| [ -count, index ] }.first(MAX_PER_BOOK).map { |genre, _| genre.name }
  end

  # A book is fiction or it isn't: keep whichever side has more votes (fiction
  # on a tie, since novels are filed under their topics too).
  def self.drop_other_side(votes)
    fiction = votes.sum { |genre, count| genre.group == :fiction ? count : 0 }
    return votes if fiction.zero?

    strongest_fact = votes.filter_map { |genre, count| count if genre.group == :nonfiction }.max.to_i
    dropped = fiction >= strongest_fact ? :nonfiction : :fiction
    votes.reject { |genre, count| genre.group == dropped || (genre.key == :drama && count < votes.fetch(FICTION, 0)) }
  end
  private_class_method :drop_other_side

  # Specific genres with at most half the votes of the leading one are strays,
  # and so is a single vote in a long list.
  def self.drop_weak(votes, long_list:)
    strongest = votes.except(FICTION).values.max.to_i
    strong = votes.select { |genre, count| genre == FICTION || (count * 2 > strongest && !(long_list && count == 1)) }
    strong.presence || votes
  end
  private_class_method :drop_weak

  def self.matches(category)
    # "Fiction and Fantasy" is Mereb's shelf for any fiction.
    text = category.to_s.sub(/fiction and fantasy\z/i, "fiction").gsub(NOISE, " ").squish
    ALL.select { |genre| text.gsub!(genre.pattern, " ") }
  end
  private_class_method :matches
end
