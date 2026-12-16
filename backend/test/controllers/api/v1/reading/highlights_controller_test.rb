require "test_helper"

class Api::V1::Reading::HighlightsControllerTest < ActionDispatch::IntegrationTest
  BOOK = "5d41402abc4b2a76b9719d911017c592".freeze

  setup do
    @me = users(:one)
    _token, @raw = ApiToken.generate!(user: @me, name: "Kobo")
  end

  def put_highlights(highlights, book_id: BOOK, token: @raw, **extra)
    put api_v1_reading_book_highlights_path(book_id), params: { highlights: highlights, **extra }, as: :json,
      headers: { "Authorization" => "Bearer #{token}" }
    response.parsed_body
  end

  def hl(created, text, **extra)
    { created: created, text: text, chapter: "Chapter 1", page: 12, color: "yellow" }.merge(extra)
  end

  test "requires a token" do
    put api_v1_reading_book_highlights_path(BOOK), params: { highlights: [] }, as: :json
    assert_response :unauthorized
  end

  test "stores the set, creating the book with any metadata sent" do
    body = put_highlights([ hl("2026-12-01 10:00:00", "First"), hl("2026-12-02 11:00:00", "Second", note: "Mine") ],
      book: { title: "Middlemarch", authors: "George Eliot" })

    assert_response :success
    assert_equal({ "stored" => 2, "rejected" => [] }, body)
    book = @me.reading_books.find_by!(book_key: BOOK)
    assert_equal "Middlemarch", book.title
    assert_equal [ "First", "Second" ], book.reading_highlights.order(:koreader_created).pluck(:text)
    assert_equal "Mine", book.reading_highlights.find_by(text: "Second").note
  end

  test "a later set replaces the earlier one: edits, deletions and additions" do
    put_highlights([ hl("2026-12-01 10:00:00", "Keep"), hl("2026-12-02 11:00:00", "Edit me"), hl("2026-12-03 12:00:00", "Delete me") ])
    kept_id = ReadingHighlight.find_by(text: "Keep").id

    put_highlights([ hl("2026-12-01 10:00:00", "Keep"), hl("2026-12-02 11:00:00", "Edited", note: "new note"), hl("2026-12-04 09:00:00", "Added") ])

    highlights = @me.reading_books.sole.reading_highlights.order(:koreader_created)
    assert_equal [ "Keep", "Edited", "Added" ], highlights.pluck(:text)
    assert_equal "new note", highlights.second.note
    assert_equal kept_id, highlights.first.id
  end

  test "an empty set deletes every highlight of the book" do
    put_highlights([ hl("2026-12-01 10:00:00", "Gone") ])
    put_highlights([])

    assert_response :success
    assert_equal 0, ReadingHighlight.count
  end

  test "other books and other members are left alone" do
    put_highlights([ hl("2026-12-01 10:00:00", "Other book") ], book_id: "otherbook")
    _t, other_raw = ApiToken.generate!(user: users(:two), name: "Kobo")
    put_highlights([ hl("2026-12-01 10:00:00", "Other member") ], token: other_raw)

    put_highlights([])

    assert_equal [ "Other book", "Other member" ], ReadingHighlight.order(:text).pluck(:text)
  end

  test "highlights without a created timestamp are rejected; duplicates keep the last" do
    body = put_highlights([ hl(nil, "No key"), hl("2026-12-01 10:00:00", "One"), hl("2026-12-01 10:00:00", "Two"), "junk" ])

    assert_equal 1, body["stored"]
    assert_equal [ 0, 3 ], body["rejected"].pluck("index")
    assert_equal [ "Two" ], ReadingHighlight.pluck(:text)
  end

  test "values are trimmed to size" do
    put_highlights([ hl("2026-12-01 10:00:00", "x" * 30_000, chapter: "c" * 1_000, page: -5) ])

    highlight = ReadingHighlight.sole
    assert_equal ReadingSync::ReplaceHighlights::TEXT_MAX, highlight.text.length
    assert_equal 500, highlight.chapter.length
    assert_equal 0, highlight.page
  end

  test "bad book ids and payloads get JSON errors" do
    put_highlights([], book_id: "bad id!")
    assert_response :unprocessable_content
    assert_equal "invalid_book_id", response.parsed_body["error"]

    put_highlights("nope")
    assert_response :unprocessable_content
    assert_equal "invalid_highlights", response.parsed_body["error"]
  end
end
