module Books
  # Scores how likely two books are the same edition. Scores run 0..1;
  # the admin review queue shows pairs at or above Books::DuplicateScanner's threshold.
  class DuplicateMatcher
    Match = Struct.new(:score, :reasons, keyword_init: true)

    # Highest score for a pair on weak evidence (no comparable author, or only a
    # shared main title): enough for the review queue, below CatalogueMatch::MIN_SCORE
    # and the admin page's "likely".
    WEAK_EVIDENCE_CEILING = 0.89

    # Book attributes the matcher reads; the scanner selects only these.
    FIELDS = %i[id title title_en title_romanized author author_romanized
                isbn publisher published_at page_count language].freeze

    # Ethiopic letters that are written differently but pronounced the same.
    # Each row is a consonant's 7 vowel orders, so the order offset carries over.
    HOMOPHONE_ROWS = {
      0x1210 => 0x1200, # ሐ -> ሀ
      0x1280 => 0x1200, # ኀ -> ሀ
      0x1220 => 0x1230, # ሠ -> ሰ
      0x12D0 => 0x12A0, # ዐ -> አ
      0x1340 => 0x1338  # ፀ -> ጸ
    }.freeze
    # In these rows the 1st and 4th orders (ሀ/ሃ, አ/ኣ) are also interchangeable.
    GUTTURAL_ROWS = [ 0x1200, 0x12A0 ].freeze

    ETHIOPIC = /\p{Ethiopic}/
    ETHIOPIC_NUMERALS = "፩-፼"
    # Words (normalized) that put a volume number right after them: "ቅጽ ፪", "Vol. 2",
    # "ቁ.3". ቅፅ and መጽሐፍ normalize to ቅጽ and መጽሀፍ.
    VOLUME_WORDS = %w[vol volume part book no number ቅጽ ክፍል ጥራዝ ቁ ቁጥር መጽሀፍ].to_set.freeze

    def self.normalize(text)
      return "" if text.blank?

      text = text.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "") # lamtké -> lamtke
      text = text.each_char.map { |char| fold_ethiopic(char) }.join
      text.downcase.gsub(/[^\p{L}\p{N}\s]/, " ").squish
    end

    def self.fold_ethiopic(char)
      code = char.ord
      return char unless code.between?(0x1200, 0x135A)

      row = code & ~0x7
      order = code & 0x7
      row = HOMOPHONE_ROWS.fetch(row, row)
      order = 0 if order == 3 && GUTTURAL_ROWS.include?(row)
      (row + order).chr(Encoding::UTF_8)
    end

    # Spelled-out numbers that mark a volume or part ("ክፍል ሁለት", "Part Two"),
    # in normalized form (ሦስት and ዐሥር fold to ሶስት and አስር).
    NUMBER_WORDS = {
      "አንድ" => 1, "ሁለት" => 2, "ሶስት" => 3, "አራት" => 4, "አምስት" => 5,
      "ስድስት" => 6, "ሰባት" => 7, "ስምንት" => 8, "ዘጠኝ" => 9, "አስር" => 10,
      "አንደኛ" => 1, "ሁለተኛ" => 2, "ሶስተኛ" => 3, "አራተኛ" => 4, "አምስተኛ" => 5,
      "one" => 1, "two" => 2, "three" => 3, "four" => 4, "five" => 5,
      "six" => 6, "seven" => 7, "eight" => 8, "nine" => 9, "ten" => 10,
      "first" => 1, "second" => 2, "third" => 3, "fourth" => 4, "fifth" => 5,
      "i" => 1, "ii" => 2, "iii" => 3, "iv" => 4, "v" => 5
    }.freeze

    # Volume/part numbers in a title: "ቅጽ ፪", "Volume 2" and "Part Two" all give ["2"].
    # A number counts when a volume word comes right before it, or when it is a bare
    # numeral ending the title ("ኅብረ ብዕር ፫", "የአእምሮ ጉዳይ 2 (…)"). Number words and
    # roman numerals only count after a volume word, so "one" or "I" in a title
    # don't; four-digit numbers are years, not volumes. Series positions are left
    # out: see series_numbers.
    def self.volume_numbers(text)
      return [] if text.blank?

      text = text.gsub(/\([^()]*\)/) { |group| series_position?(group) ? " " : group }
      words = normalize(text).split
      main = normalize(text.split(/[:፡(]/).first).split

      numbers = numbers_after_volume_words(words)
      numbers += [ words.last, main.last ].uniq.compact.filter_map { |word| volume_value(word) }
      numbers.map(&:to_s).uniq.sort
    end

    # The book's place in a series, from a note like "(A Song of Ice and Fire, Book 1)",
    # "(Women's Murder Club, #1)" or "(የልጆች መጻሕፍት ቁ ፩)". One edition often lists it
    # and another leaves it out, so it only tells books apart when both have one.
    def self.series_numbers(text)
      return [] if text.blank?

      text.scan(/\([^()]*\)/).select { |group| series_position?(group) }.flat_map do |group|
        words = normalize(group).split
        numbers_after_volume_words(words).presence || [ volume_value(words.last) ].compact
      end.map(&:to_s).uniq.sort
    end

    # A parenthesized note naming a series and a position in it. "(ቅጽ 2)" alone is
    # the volume itself, not a series position.
    def self.series_position?(group)
      words = normalize(group).split
      return false if words.size < 2 || VOLUME_WORDS.include?(words.first)

      group.match?(/#\s*[\d#{ETHIOPIC_NUMERALS}]+\s*\)\z/) || numbers_after_volume_words(words).any?
    end

    def self.numbers_after_volume_words(words)
      words.each_cons(2).filter_map do |marker, word|
        volume_value(word, words: true) if VOLUME_WORDS.include?(marker)
      end
    end

    def self.volume_value(word, words: false)
      return NUMBER_WORDS[word] if words && NUMBER_WORDS.key?(word)
      return unless word&.match?(/\A(?:\d+|[#{ETHIOPIC_NUMERALS}]+)\z/)

      value = ethiopic_to_i(word)
      value if value.positive? && value < 1000
    end

    # "፲፪" -> 12, "፪፻" -> 200; plain digit strings pass through.
    def self.ethiopic_to_i(numeral)
      return numeral.to_i if numeral.match?(/\A\d+\z/)

      total = current = 0
      numeral.each_char do |char|
        code = char.ord
        if code.between?(0x1369, 0x1371) then current += code - 0x1368          # ፩-፱
        elsif code.between?(0x1372, 0x137A) then current += (code - 0x1371) * 10 # ፲-፺
        elsif code == 0x137B then total += [ current, 1 ].max * 100; current = 0 # ፻
        elsif code == 0x137C then total = [ total + current, 1 ].max * 10_000; current = 0 # ፼
        end
      end
      total + current
    end

    # Hyphen-free ISBN-10/13 when the checksum holds, otherwise nil. Imported rows
    # have publisher names in the isbn column, so the checksum matters.
    def self.valid_isbn(value)
      digits = value.to_s.upcase.delete("^0-9X")
      case digits.length
      when 10
        return unless digits.match?(/\A\d{9}[\dX]\z/)

        sum = digits.chars.each_with_index.sum { |c, i| (c == "X" ? 10 : c.to_i) * (10 - i) }
        isbn13_from10(digits) if (sum % 11).zero?
      when 13
        return unless digits.match?(/\A\d{13}\z/)

        sum = digits.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) }
        digits if (sum % 10).zero?
      end
    end

    def self.isbn13_from10(isbn10)
      core = "978#{isbn10[0, 9]}"
      check = (10 - core.chars.each_with_index.sum { |c, i| c.to_i * (i.even? ? 1 : 3) } % 10) % 10
      "#{core}#{check}"
    end

    # Precomputed normalized values for one book, so a scan normalizes each book once.
    class Profile
      attr_reader :book, :titles, :main_titles, :authors, :isbn, :volumes, :series, :publisher

      def initialize(book)
        @book = book
        raw_titles = [ book.title, book.title_en, book.title_romanized ].compact_blank
        @titles = raw_titles.map { |t| DuplicateMatcher.normalize(t) }.compact_blank.uniq
        @main_titles = raw_titles.map { |t| DuplicateMatcher.normalize(t.split(/[:፡\-–—(]/).first) }.compact_blank.uniq
        @authors = author_unknown? ? [] : [ book.author, book.author_romanized ].map { |a| DuplicateMatcher.normalize(a) }.compact_blank.uniq
        @isbn = DuplicateMatcher.valid_isbn(book.isbn)
        @volumes = raw_titles.flat_map { |t| DuplicateMatcher.volume_numbers(t) }.uniq.sort
        @series = raw_titles.flat_map { |t| DuplicateMatcher.series_numbers(t) }.uniq.sort
        @publisher = DuplicateMatcher.normalize(book.publisher)
      end

      # Books are only compared with books sharing at least one of these keys.
      def block_keys
        keys = (titles + authors).flat_map(&:split).select { |word| word.length >= (word.match?(ETHIOPIC) ? 2 : 3) }
        keys = keys.map { |word| "w:#{word}" }
        # The whole title: a selective key that still pairs "It" with "It" when
        # its words are too short, or too common, to form a usable block.
        keys += (titles + main_titles).map { |title| "t:#{title.delete(" ")}" }
        keys << "isbn:#{isbn}" if isbn
        keys.uniq
      end

      def author_unknown?
        book.author.blank? || book.author == Book::UNKNOWN_AUTHOR
      end
    end

    def profile(book)
      Profile.new(book)
    end

    # same_work: true compares works rather than editions (search results,
    # "is this already in the catalogue?"), so different ISBNs, page counts and
    # languages don't count against a match. Language is also unreliable data:
    # the column defaults to "am" and imports mix "en" with "English".
    def match(a, b, same_work: false)
      a = profile(a) unless a.is_a?(Profile)
      b = profile(b) unless b.is_a?(Profile)
      reasons = []

      if a.isbn && a.isbn == b.isbn
        return Match.new(score: 1.0, reasons: [ "Same ISBN (#{a.isbn})" ])
      end

      # Weak evidence caps the final score (after the bonuses below) so the pair
      # gets a careful look in review instead of being matched automatically.
      ceiling = nil

      # A main title ("Oromay" from "Oromay: A Novel") is compared with the other
      # book's full title, so an edition with a subtitle still matches one without.
      title = [ best_similarity(a.titles + a.main_titles, b.titles), best_similarity(a.titles, b.main_titles) ].compact.max
      # Two main titles alone may just be a shared series name: "Star Wars: Heir
      # to the Empire" vs "Star Wars: Dark Force Rising".
      main_only = best_similarity(a.main_titles, b.main_titles)
      if main_only && main_only > title.to_f
        title = main_only
        ceiling = WEAK_EVIDENCE_CEILING
        reasons << "Main title #{percent(title)}, full titles differ"
      elsif title
        reasons << "Title #{percent(title)}"
      else
        # e.g. an Amharic-only title vs a Latin-only one: nothing comparable.
        title = 0.0
        reasons << "Titles are in different scripts"
      end

      author = best_similarity(a.authors, b.authors)
      score = if author
        reasons << "Author #{percent(author)}"
        0.65 * title + 0.35 * author
      else
        reasons << "Author unknown on one side"
        # Title alone is weak evidence.
        ceiling = WEAK_EVIDENCE_CEILING
        title * 0.9
      end

      if a.isbn && b.isbn && !same_work
        score -= 0.25
        reasons << "Different ISBNs"
      end

      if a.volumes != b.volumes
        score *= 0.6
        reasons << "Volume numbers differ (#{a.volumes.join(",").presence || "none"} vs #{b.volumes.join(",").presence || "none"})"
      elsif a.series.any? && b.series.any? && a.series != b.series
        score *= 0.6
        reasons << "Series numbers differ (#{a.series.join(",")} vs #{b.series.join(",")})"
      end

      if !same_work && a.book.language.present? && b.book.language.present? && a.book.language != b.book.language
        score -= 0.15
        reasons << "Languages differ (#{a.book.language} vs #{b.book.language})"
      end

      if a.publisher.present? && a.publisher == b.publisher
        score += 0.03
        reasons << "Same publisher"
      end

      year_a, year_b = a.book.published_at&.year, b.book.published_at&.year
      if year_a && year_b
        if year_a == year_b
          score += 0.03
          reasons << "Same year"
        elsif (year_a - year_b).abs > 1
          reasons << "Published years differ (#{year_a} vs #{year_b})"
        end
      end

      pages_a, pages_b = a.book.page_count.to_i, b.book.page_count.to_i
      if pages_a.positive? && pages_b.positive?
        ratio = [ pages_a, pages_b ].min.to_f / [ pages_a, pages_b ].max
        if ratio >= 0.95
          score += 0.03
          reasons << "Page counts match"
        elsif ratio < 0.7 && !same_work
          score -= 0.05
          reasons << "Page counts differ (#{pages_a} vs #{pages_b})"
        end
      end

      score = [ score, ceiling ].min if ceiling
      Match.new(score: score.clamp(0.0, 1.0).round(3), reasons: reasons)
    end

    private

    # Highest similarity across every same-script pairing of the two value lists,
    # so an Amharic title matches the other book's Amharic title and a romanized
    # one its romanized counterpart. nil when there's nothing to compare.
    def best_similarity(left, right)
      scores = left.product(right).filter_map do |x, y|
        next if x.match?(ETHIOPIC) != y.match?(ETHIOPIC)
        next 1.0 if x.delete(" ") == y.delete(" ") # "እስከመቃብር" vs "እስከ መቃብር"

        characters = [ jaro_winkler(x, y), jaro_winkler(sorted_words(x), sorted_words(y)) ].max
        [ characters, word_overlap(x, y) ].min
      end
      scores.max
    end

    # Share of words with a close counterpart on the other side. Character
    # similarity alone rates "Sample Book One" vs "Sample Book Two" ~94%
    # because of the long shared prefix; whole-word differences pull that down.
    def word_overlap(x, y)
      left, right = x.split, y.split
      close = ->(word, others) { others.map { |other| jaro_winkler(word, other) }.max.then { |s| s >= 0.85 ? s : 0.0 } }
      total = left.sum { |word| close.(word, right) } + right.sum { |word| close.(word, left) }
      total / (left.size + right.size)
    end

    def sorted_words(text)
      text.split.sort.join(" ")
    end

    def percent(value)
      "#{(value * 100).round}%"
    end

    def jaro_winkler(s1, s2)
      return 1.0 if s1 == s2
      return 0.0 if s1.empty? || s2.empty?

      a, b = s1.chars, s2.chars
      window = [ [ a.size, b.size ].max / 2 - 1, 0 ].max
      a_matched = Array.new(a.size, false)
      b_matched = Array.new(b.size, false)
      matches = 0

      a.each_with_index do |char, i|
        from = [ 0, i - window ].max
        to = [ i + window, b.size - 1 ].min
        (from..to).each do |j|
          next if b_matched[j] || b[j] != char

          a_matched[i] = b_matched[j] = true
          matches += 1
          break
        end
      end
      return 0.0 if matches.zero?

      a_chars = a.each_index.select { |i| a_matched[i] }.map { |i| a[i] }
      b_chars = b.each_index.select { |j| b_matched[j] }.map { |j| b[j] }
      transpositions = a_chars.zip(b_chars).count { |x, y| x != y } / 2.0

      jaro = (matches.to_f / a.size + matches.to_f / b.size + (matches - transpositions) / matches) / 3
      prefix = a.zip(b).take(4).take_while { |x, y| x == y }.size
      jaro + prefix * 0.1 * (1 - jaro)
    end
  end
end
