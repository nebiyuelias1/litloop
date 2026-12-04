# Draws the default avatar for users without a profile photo: a reader
# peeking over something bookish (an open book, a hardback, a scroll, a cup
# of tea...), as an inline SVG on a tinted book-paper tile.
#
# Every feature is picked from a digest of the seed, so a user always gets the
# same reader, and nothing about them leaves the app. The book's drop cap is
# the user's own initial, in whatever script their name is written in.
#
# The reader is drawn as a book illustration: ink lines on a paper-coloured
# face and ink hair, from hairstyles that don't read as a man's or a woman's.
# A default nobody chose shouldn't assign anyone a skin tone or a gender.
class ReaderAvatar
  INK = "#282219".freeze
  PAPER = "#fdfbf6".freeze
  GILT = "#c9a45c".freeze
  RUBRIC = "#a8332e".freeze
  PARCHMENT = "#f3e7c9".freeze

  TINTS = %w[#efe0bd #d7e0d3 #ead5cf #d6dde6 #e3dbc9 #f3e6cf].freeze
  CLOTHS = %w[#134e4a #8c3130 #2c3e5c #4a5229 #5b2f4a #6b4423].freeze
  # Faces and hands share the page colour; hair is ink.
  SKIN = PAPER
  HAIR = INK
  CAT_COLORS = [ INK, "#c98a4b", "#9a9187" ].freeze

  SCENES = %i[drop_cap_book hardback book_stack tea_break manuscript_scroll writer book_cat].freeze
  # Scenes that leave the lower face visible get a smile.
  SCENES_SHOWING_MOUTH = %i[book_stack tea_break writer].freeze
  HAIR_STYLES = %i[short curly side_part buzz tousled beanie].freeze
  EXPRESSIONS = %i[neutral side_glance content wink surprised].freeze
  GLASSES = %i[none round square].freeze
  EXTRAS = %i[none pencil].freeze

  STROKE = %(stroke="#{INK}" stroke-linejoin="round" stroke-linecap="round").freeze

  def self.for(user)
    seed = user.id ? "user-#{user.id}" : "guest-#{user.name}"
    new(seed: seed, initial: user.name_initial)
  end

  def initialize(seed:, initial:)
    @bytes = Digest::SHA256.digest("litloop-reader-#{seed}").bytes
    @initial = ERB::Util.html_escape(initial.to_s.first || "")
  end

  def features
    @features ||= {
      scene: SCENES[@bytes[0] % SCENES.size],
      hair: HAIR_STYLES[@bytes[1] % HAIR_STYLES.size],
      expression: EXPRESSIONS[@bytes[2] % EXPRESSIONS.size],
      # Most readers go without glasses or accessories, so the ones that
      # have them stand out.
      glasses: @bytes[3] < 154 ? :none : GLASSES[1 + @bytes[3] % 2],
      extra: @bytes[4] < 128 ? :none : :pencil,
      tint: TINTS[@bytes[5] % TINTS.size],
      cloth_index: @bytes[6] % CLOTHS.size,
      cat: CAT_COLORS[@bytes[9] % CAT_COLORS.size]
    }
  end

  def to_svg
    hair_back, hair_front = hair
    <<~SVG.squish.html_safe
      <svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" focusable="false">
        <rect width="100" height="100" fill="#{features[:tint]}"/>
        #{hair_back}
        <circle cx="50" cy="52" r="20" fill="#{skin}" #{STROKE} stroke-width="2"/>
        #{hair_front}#{extra}#{eyes}#{glasses}
        #{mouth}#{send(features[:scene])}
      </svg>
    SVG
  end

  private

  def skin = SKIN
  def cloth = CLOTHS[features[:cloth_index]]
  def cloth_at(offset) = CLOTHS[(features[:cloth_index] + offset) % CLOTHS.size]

  # --- Hair: [drawn behind the head, drawn over it] -------------------------

  def hair
    c = HAIR
    case features[:hair]
    when :short
      [ "", %(<path d="M30 48c0-14 9-21 20-21s20 7 20 21c-4-6-10-9-20-9s-16 3-20 9z" fill="#{c}"/>) ]
    when :curly
      curls = [ [ 30, 38 ], [ 38, 29 ], [ 50, 26 ], [ 62, 29 ], [ 70, 38 ], [ 74, 50 ], [ 26, 50 ], [ 34, 32 ], [ 66, 32 ] ]
      [ %(<g fill="#{c}">#{curls.map { |x, y| %(<circle cx="#{x}" cy="#{y}" r="10"/>) }.join}</g>),
        %(<path d="M31 46c3-7 10-10 19-10s16 3 19 10c-6-2-12-3-19-3s-13 1-19 3z" fill="#{c}"/>) ]
    when :side_part
      [ "", %(<path d="M30 45c2-12 10-18 20-18 11 0 18 6 20 18-6-5-9-8-11-12-5 6-14 9-29 12z" fill="#{c}"/>) ]
    when :buzz
      [ "", %(<path d="M33 40c4-9 10-12 17-12s13 3 17 12c-5-3-11-4-17-4s-12 1-17 4z" fill="#{c}"/>) ]
    when :tousled
      [ "", %(<path d="M29 48c-1-13 8-21 21-21 12 0 21 7 21 19l-4-3-2 4-5-5-3 4-6-5-4 5-5-4-3 5-4-3z" fill="#{c}"/>) ]
    when :beanie
      [ "", %(<path d="M29 47c0-13 9-21 21-21s21 8 21 21z" fill="#{cloth_at(2)}" #{STROKE} stroke-width="2"/>) +
            %(<rect x="27" y="43" width="46" height="7" rx="3" fill="#{cloth_at(2)}" #{STROKE} stroke-width="2"/>) +
            %(<circle cx="50" cy="25" r="3.5" fill="#{GILT}" #{STROKE} stroke-width="1.5"/>) ]
    end
  end

  # --- Face ------------------------------------------------------------------

  def eyes
    case features[:expression]
    when :neutral
      eye_dots(42, 58, 54) + brows("M38 47.5q4-2 8 0M54 47.5q4-2 8 0")
    when :side_glance
      eye_dots(44, 60, 54) + brows("M38 48q4-1 8 1M54 47q4-2 8 0")
    when :content
      %(<path d="M39 55q3 2.5 6 0M55 55q3 2.5 6 0" #{STROKE} stroke-width="2" fill="none"/>)
    when :wink
      %(<circle cx="42" cy="54" r="2.3" fill="#{INK}"/>) +
        %(<path d="M55 55q3 2.5 6 0" #{STROKE} stroke-width="2" fill="none"/>) + brows("M38 47q4-3 8 0")
    when :surprised
      eye_dots(42, 58, 52.5) + brows("M38 45q4-3 8 0M54 45q4-3 8 0")
    end
  end

  def eye_dots(left, right, y)
    %(<circle cx="#{left}" cy="#{y}" r="2.3" fill="#{INK}"/><circle cx="#{right}" cy="#{y}" r="2.3" fill="#{INK}"/>)
  end

  def brows(path)
    %(<path d="#{path}" #{STROKE} stroke-width="1.6" fill="none"/>)
  end

  def glasses
    case features[:glasses]
    when :round
      %(<circle cx="42" cy="54" r="5.4" fill="none" #{STROKE} stroke-width="2"/>) +
        %(<circle cx="58" cy="54" r="5.4" fill="none" #{STROKE} stroke-width="2"/>) +
        %(<path d="M47.4 54h5.2" #{STROKE} stroke-width="2"/>)
    when :square
      %(<rect x="36" y="50" width="12" height="8" rx="2" fill="none" #{STROKE} stroke-width="2"/>) +
        %(<rect x="52" y="50" width="12" height="8" rx="2" fill="none" #{STROKE} stroke-width="2"/>) +
        %(<path d="M48 54h4" #{STROKE} stroke-width="2"/>)
    else ""
    end
  end

  def extra
    case features[:extra]
    when :pencil
      %(<path d="M66 30l10 18" stroke="#e2b443" stroke-width="3.2" stroke-linecap="round"/>) +
        %(<path d="M75 46l1.6 3.2" stroke="#{INK}" stroke-width="1.6" stroke-linecap="round"/>)
    else ""
    end
  end

  def mouth
    return "" unless SCENES_SHOWING_MOUTH.include?(features[:scene])

    %(<path d="M45 64q5 4 10 0" #{STROKE} stroke-width="1.8" fill="none"/>)
  end

  # --- Shared props ----------------------------------------------------------

  def hand(x, y, rx: 5, ry: 7)
    %(<ellipse cx="#{x}" cy="#{y}" rx="#{rx}" ry="#{ry}" fill="#{skin}" #{STROKE} stroke-width="2"/>)
  end

  def torso
    %(<path d="M14 100 Q18 74 50 72 Q82 74 86 100Z" fill="#{cloth_at(3)}" #{STROKE} stroke-width="2"/>)
  end

  def open_book
    %(<path d="M12 64 Q31 58 50 66 Q69 58 88 64 L90 100 L10 100Z" fill="#{cloth}" #{STROKE} stroke-width="2.4"/>) +
      %(<path d="M16 66 Q33 61 50 68 Q67 61 84 66 L85 100 L15 100Z" fill="#{PAPER}" #{STROKE} stroke-width="1.6"/>) +
      %(<path d="M50 68V100" #{STROKE} stroke-width="1.6"/>)
  end

  def text_lines(path)
    %(<path d="#{path}" stroke="#{INK}" stroke-width="1.1" opacity=".45" fill="none"/>)
  end

  # --- Scenes: what the reader is peeking over -------------------------------

  def drop_cap_book
    open_book +
      %(<text x="31" y="90" font-family="Georgia,'Noto Serif Ethiopic',serif" font-style="italic" font-weight="700" ) +
      %(font-size="20" fill="#{RUBRIC}" text-anchor="middle">#{@initial}</text>) +
      text_lines("M57 76q10-3 20 0M57 83q10-3 20 0M57 90q10-3 20 0") +
      hand(15, 78) + hand(85, 78)
  end

  def hardback
    %(<g transform="rotate(-7 50 82)">) +
      %(<rect x="22" y="62" width="56" height="44" rx="3" fill="#{cloth}" #{STROKE} stroke-width="2.4"/>) +
      %(<rect x="27" y="67" width="46" height="34" rx="2" fill="none" stroke="#{GILT}" stroke-width="1.4"/>) +
      %(<path d="M50 74l5 6-5 6-5-6z" fill="#{GILT}"/><path d="M36 92h28" stroke="#{GILT}" stroke-width="1.6"/></g>) +
      hand(22, 82) + hand(78, 76)
  end

  def book_stack
    torso +
      %(<rect x="20" y="72" width="60" height="9" rx="2" fill="#{cloth_at(2)}" #{STROKE} stroke-width="2"/>) +
      %(<rect x="72" y="74" width="6" height="5" fill="#{PAPER}"/>) +
      %(<rect x="14" y="81" width="68" height="10" rx="2" fill="#{cloth_at(4)}" #{STROKE} stroke-width="2"/>) +
      %(<rect x="16" y="83" width="6" height="6" fill="#{PAPER}"/><path d="M40 86h20" stroke="#{GILT}" stroke-width="1.4"/>) +
      %(<rect x="22" y="91" width="62" height="12" rx="2" fill="#{cloth}" #{STROKE} stroke-width="2"/>) +
      %(<rect x="76" y="93" width="6" height="8" fill="#{PAPER}"/>)
  end

  def tea_break
    torso +
      %(<path d="M24 46q-4-5 0-10t0-10M30 40q-3-4 0-8" stroke="#{INK}" stroke-width="1.4" opacity=".4" fill="none" stroke-linecap="round"/>) +
      %(<path d="M37 72h26v18a8 8 0 0 1-8 8H45a8 8 0 0 1-8-8z" fill="#{PAPER}" #{STROKE} stroke-width="2.2"/>) +
      %(<path d="M63 76h4a5 5 0 0 1 0 10h-4" fill="none" #{STROKE} stroke-width="2.2"/>) +
      %(<path d="M42 82h16" stroke="#{cloth}" stroke-width="3"/>) +
      hand(35, 86, ry: 6) + hand(66, 92, ry: 6)
  end

  # Red rubrics over black text, after Ethiopian illuminated manuscripts.
  def manuscript_scroll
    %(<rect x="14" y="66" width="72" height="34" fill="#{PARCHMENT}" #{STROKE} stroke-width="2"/>) +
      %(<rect x="10" y="62" width="80" height="7" rx="3.5" fill="#d9c08f" #{STROKE} stroke-width="2"/>) +
      %(<path d="M22 76h56" stroke="#{RUBRIC}" stroke-width="2.4" stroke-dasharray="5 2"/>) +
      %(<path d="M22 83h56M22 90h56M22 97h40" stroke="#{INK}" stroke-width="1.8" stroke-dasharray="3 1.6 5 1.6" opacity=".6"/>) +
      hand(15, 66) + hand(85, 66)
  end

  def writer
    torso +
      %(<g transform="rotate(-8 50 88)"><rect x="16" y="74" width="62" height="34" rx="2" fill="#{PAPER}" #{STROKE} stroke-width="2"/>) +
      text_lines("M23 83h40M23 90h46M23 97h30") + "</g>" +
      %(<path d="M76 92 Q80 72 94 56 Q88 76 76 92Z" fill="#{PAPER}" #{STROKE} stroke-width="1.8"/>) +
      %(<path d="M76 92l12-28" #{STROKE} stroke-width="1.2"/>) +
      hand(76, 93, ry: 5.5)
  end

  def book_cat
    cat = features[:cat]
    pupils = cat == INK ? GILT : INK
    open_book +
      text_lines("M24 78q10-3 20 0M24 85q10-3 20 0") +
      %(<path d="M58 100 Q57 78 70 74 Q83 78 82 100Z" fill="#{cat}" #{STROKE} stroke-width="2"/>) +
      %(<path d="M61 70l2-9 6 6M79 70l-2-9-6 6" fill="#{cat}" #{STROKE} stroke-width="2"/>) +
      %(<circle cx="70" cy="72" r="9.5" fill="#{cat}" #{STROKE} stroke-width="2"/>) +
      %(<circle cx="66.5" cy="72" r="1.5" fill="#{pupils}"/><circle cx="73.5" cy="72" r="1.5" fill="#{pupils}"/>) +
      hand(15, 78)
  end
end
