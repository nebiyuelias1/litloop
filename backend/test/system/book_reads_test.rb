require "application_system_test_case"

class BookReadsTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @book_club = book_clubs(:one)
    Book.rebuild_search_index
    login_as @user
  end

  test "the schedule wizard goes from type to details to meetup" do
    visit new_book_club_book_read_path(@book_club)

    assert_selector "h1", text: "Schedule a Book Read"
    assert_selector "legend", text: "What are we reading?"
    assert_selector "[aria-current='step']", text: "Type"
    assert_no_button "Schedule Read"

    choose_type "poll"
    click_on "Continue"
    assert_selector "[aria-current='step']", text: "Details"
    assert_selector "#poll_fields", visible: true
    assert_no_selector "#book_selection_field", visible: true

    click_on "Back"
    choose_type "book"
    click_on "Continue"
    assert_selector "#book_selection_field", visible: true
    assert_no_selector "#poll_fields", visible: true

    # A step won't continue until its required fields are filled
    click_on "Continue"
    assert_text "Pick a book from the search results."
    assert_selector "[aria-current='step']", text: "Details"
  end

  test "creating a book read with a specific book" do
    book = books(:one)
    visit new_book_club_book_read_path(@book_club)

    click_on "Continue"
    pick_book book
    click_on "Continue"

    assert_selector "h2", text: "When and where do we meet?"
    click_on "Schedule Read"
    assert_text "Choose when you'll meet."

    pick_datetime "Meetup Time", 1.week.from_now, hour: 15, minute: 30
    fill_in "Meetup Location", with: "Starbucks"

    click_on "Schedule Read"

    assert_selector "dialog[open]", text: "It's on the calendar"
    assert_text book.title

    # The flyer is the next step; the sheet hands off to it
    within("#scheduled_dialog") { click_on "Share the flyer" }
    assert_selector "#share_flyer_dialog[open]"
    assert_no_selector "#scheduled_dialog[open]"

    # Only once: a reload doesn't stamp it again
    refresh
    assert_no_selector "#scheduled_dialog"
  end

  test "picking a meetup place from search and opening it in maps" do
    book = books(:one)
    place = PlaceSearch::GooglePlaces::Result.new(place_id: "ChIJtomoca123", name: "Tomoca Coffee", address: "Wawel St, Addis Ababa")
    fake_search = Object.new
    fake_search.define_singleton_method(:search) { |query| query.downcase.start_with?("tomo") ? [ place ] : [] }

    PlaceSearch::GooglePlaces.stub(:configured?, true) do
      PlaceSearch::GooglePlaces.stub(:new, fake_search) do
        visit new_book_club_book_read_path(@book_club)

        click_on "Continue"
        pick_book book
        click_on "Continue"
        pick_datetime "Meetup Time", 1.week.from_now, hour: 15, minute: 30

        fill_in "Meetup Location", with: "Tomo"
        find("[data-place-autocomplete-target='results'] button", text: "Tomoca Coffee", wait: 5).click

        assert_field "Meetup Location", with: "Tomoca Coffee"
        assert_selector "[data-place-autocomplete-target='selected']", text: "Wawel St, Addis Ababa"

        click_on "Schedule Read"
        assert_selector "dialog[open]", text: "It's on the calendar"
      end
    end

    book_read = BookRead.last
    assert_equal "ChIJtomoca123", book_read.meetup_place_id
    assert_equal "Wawel St, Addis Ababa", book_read.meetup_address
    assert_selector "a[href='#{book_read.meetup_map_url}']", text: "Tomoca Coffee"
  end

  test "retyping the meetup location after picking a place drops the place" do
    place = PlaceSearch::GooglePlaces::Result.new(place_id: "ChIJtomoca123", name: "Tomoca Coffee", address: "Wawel St")
    fake_search = Object.new
    fake_search.define_singleton_method(:search) { |_query| [ place ] }

    PlaceSearch::GooglePlaces.stub(:configured?, true) do
      PlaceSearch::GooglePlaces.stub(:new, fake_search) do
        visit new_book_club_book_read_path(@book_club)
        click_on "Continue"
        pick_book books(:one)
        click_on "Continue"

        fill_in "Meetup Location", with: "Tomo"
        find("[data-place-autocomplete-target='results'] button", text: "Tomoca Coffee", wait: 5).click
        assert_equal "ChIJtomoca123", find("#book_read_meetup_place_id", visible: false).value

        fill_in "Meetup Location", with: "My place"
        assert_equal "", find("#book_read_meetup_place_id", visible: false).value
        assert_equal "", find("#book_read_meetup_address", visible: false).value
        assert_no_selector "[data-place-autocomplete-target='selected']", visible: true
      end
    end
  end

  test "creating a book read via a poll with options" do
    visit new_book_club_book_read_path(@book_club)

    choose_type "poll"
    click_on "Continue"

    fill_in "Poll Question", with: "What should we read next?"
    pick_datetime "Voting Ends On", 3.days.from_now, hour: 23, minute: 55

    # Add Poll Options
    within "#poll_options" do
      within ".poll-option-field:nth-child(1)" do
        type_poll_option "The Great Gatsby"
      end

      within ".poll-option-field:nth-child(2)" do
        type_poll_option "1984"
      end

      click_button "Add Another Option"

      within ".poll-option-field:nth-child(3)" do
        type_poll_option "Brave New World"
      end
    end

    click_on "Continue"
    pick_datetime "Meetup Time", 1.week.from_now, hour: 15, minute: 30
    fill_in "Meetup Location", with: "Public Library"

    click_on "Schedule Read"

    assert_selector "dialog[open]", text: "It's on the calendar"
    assert_text "What should we read next?"
    assert_text "The Great Gatsby"
    assert_text "1984"
    assert_text "Brave New World"
    assert_text "Public Library"
    assert_text "Voting ends on"
  end

  test "a failed save reopens the step with the error and keeps the type" do
    visit new_book_club_book_read_path(@book_club)

    choose_type "swap"
    click_on "Continue"
    fill_in "Swap Name", with: "Winter Swap"
    click_on "Continue"

    pick_datetime "Meetup Time", 1.week.from_now, hour: 15, minute: 30
    fill_in "Max Capacity", with: "1"
    click_on "Schedule Read"

    assert_text "Please fix the following before saving"
    assert_selector "[aria-current='step']", text: "Meetup"
    assert_field "Max Capacity", with: "1"

    click_on "Back"
    assert_field "Swap Name", with: "Winter Swap"
    click_on "Back"
    assert find("input[name='selection_type'][value='swap']", visible: false).checked?
  end

  test "shows finalize poll button when poll expired and not finalized" do
    poll = polls(:two)
    book_read = poll.book_read
    book_club = book_read.book_club
    poll.poll_options.build(content: "Option A")
    poll.poll_options.build(content: "Option B")
    poll.save!
    poll.update!(end_date: 1.days.ago, finalized_at: nil)

    login_as book_club.owner
    visit book_club_book_read_path(book_club, book_read)

    assert_selector "a", text: "Finalize Poll"
  end

  test "a poll needs a question, two options and an end date before continuing" do
    visit new_book_club_book_read_path(@book_club)

    choose_type "poll"
    click_on "Continue"
    click_on "Continue"

    assert_text "Add a poll question."
    assert_text "Add at least two books to vote on."
    assert_text "Choose when voting ends."
    assert_selector "[aria-current='step']", text: "Details"
  end

  test "editing an existing book read with past poll end date allows submit" do
    book_read = book_reads(:one)
    Poll.create!(
      book_read: book_read,
      text: "Pick the next read",
      end_date: 1.day.ago,
      poll_options_attributes: [ { content: "Option 1" }, { content: "Option 2" } ]
    )

    visit edit_book_club_book_read_path(@book_club, book_read)
    fill_in "Meetup Location", with: "Updated Meetup Spot"

    click_on "Save Changes"

    assert_text "Book read was successfully updated."
    assert_text "Updated Meetup Spot"
  end

  test "creating a book swap shows it on the session and club pages" do
    visit new_book_club_book_read_path(@book_club)

    choose_type "swap"
    click_on "Continue"
    assert_selector "#book_swap_fields", visible: true
    assert_no_selector "#book_selection_field", visible: true
    assert_no_selector "#poll_fields", visible: true

    fill_in "Swap Name", with: "December Book Swap"
    fill_in "Swap Guidelines", with: "Bring 1–3 books in good condition."
    click_on "Continue"
    pick_datetime "Meetup Time", 1.week.from_now, hour: 15, minute: 30
    fill_in "Meetup Location", with: "Tomoca Coffee"

    click_on "Schedule Read"

    assert_selector "dialog[open]", text: "It's on the calendar"
    assert_selector "h1", text: "December Book Swap"
    assert_text "Bring 1–3 books in good condition."
    assert_no_selector "#discussion_section"

    visit book_club_path(@book_club)
    assert_text "December Book Swap"
  end

  private

  # The type cards hide their radios visually; people click the card.
  def choose_type(type)
    choose "selection_type_#{type}", allow_label_click: true
  end

  def pick_book(book)
    fill_in "book_search_input", with: book.title
    find("[data-book-autocomplete-target='results'] button", text: book.title, match: :first, wait: 5).click
    assert_field "book_search_input", with: book.title
  end

  # Typing searches books, and the results list then opens over what's below
  # (e.g. "Add Another Option"). Wait for it, then close it with a click
  # outside, as a person would, so the next click can't land on it.
  def type_poll_option(title)
    fill_in "Enter book title or search...", with: title
    results = find("[data-book-autocomplete-target='results']", visible: :all)
    results.assert_matches_selector(:css, ":not(.hidden)", wait: 5)
    page.document.find("h1").click # page.document: outside the within block
    results.assert_matches_selector(:css, ".hidden", visible: :all)
  end

  def pick_datetime(label, target, hour:, minute:)
    fieldset = find("fieldset[data-controller='date-picker']", text: label)
    fieldset.find("div[data-action='click->date-picker#togglePopover']").click

    target_month = target.strftime("%B %Y")
    until fieldset.find("[data-date-picker-target='monthYear']").text == target_month
      fieldset.find("[data-action='click->date-picker#nextMonth']").click
    end

    fieldset.find("[data-date-picker-target='daysGrid'] button[data-day='#{target.day}']").click

    # Date-only pickers close on the day; date-and-time ones stay open for
    # the time. wait: 0, as the time selects are there at once or not at all.
    if fieldset.has_selector?("[data-date-picker-target='hourSelect']", visible: true, wait: 0)
      fieldset.find("[data-date-picker-target='hourSelect']").select(hour.to_s.rjust(2, "0"))
      fieldset.find("[data-date-picker-target='minuteSelect']").select(minute.to_s.rjust(2, "0"))
      # Close it by clicking outside; the open popover covers its own field.
      page.document.find("h1").click
      fieldset.assert_no_selector("[data-date-picker-target='popover']", visible: true)
    end
  end
end
