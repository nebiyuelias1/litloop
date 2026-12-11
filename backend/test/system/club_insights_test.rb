require "application_system_test_case"

class ClubInsightsSystemTest < ApplicationSystemTestCase
  setup do
    @club = book_clubs(:one)
    past_read(Book.create!(title: "Things Fall Apart", author: "Chinua Achebe", country_of_origin: "NG"))
    past_read(Book.create!(title: "ፍቅር እስከ መቃብር", author: "Haddis Alemayehu", country_of_origin: "ET"))
  end

  test "selecting countries from the list and the map, and zooming" do
    visit book_club_path(@club)
    find("[role=tab][data-tab=insights]").click

    assert_text "Explored 2 countries across 1 continent"
    assert_text "Tap a country to see the club's books from there."
    full = view_box

    # The list selects the country and zooms to it.
    find("button[data-code=NG]").click
    assert_link "Things Fall Apart"
    assert_selector "button[data-code=NG][aria-pressed=true]"
    assert_selector "svg path[data-code=NG][data-selected]"
    assert_operator view_box_after_animation[2], :<, full[2]

    # Back to the whole map, then click the shaded shape itself.
    find("button[aria-label='Show the whole map']").click
    assert_equal full, view_box_after_animation
    find("svg path[data-code=ET]").click
    assert_link "ፍቅር እስከ መቃብር"
    assert_no_link "Things Fall Apart"

    # While zoomed in, a click on a country still selects it (it isn't eaten as a drag).
    find("button[aria-label='Zoom in']").click
    assert_operator view_box_after_animation[2], :<, full[2]
    find("button[data-region=africa]").click
    view_box_after_animation
    find("svg path[data-code=NG]").click
    assert_link "Things Fall Apart"

    # Region buttons move the map.
    find("button[data-region=europe]").click
    europe = view_box_after_animation
    assert_operator europe[1], :<, 150
    assert_selector "button[data-region=europe][aria-pressed=true]"

    # The open tab is kept in the URL.
    assert_includes current_url, "tab=insights"
  end

  private

  def past_read(book)
    BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: 1.week.ago, meetup_location: "Cafe")
      .save!(validate: false)
  end

  def view_box
    evaluate_script("document.querySelector('svg.countries-map').getAttribute('viewBox')").split.map { |n| n.to_f.round(1) }
  end

  # Waits out the 320ms zoom tween.
  def view_box_after_animation
    previous = nil
    10.times do
      sleep 0.1
      current = view_box
      return current if current == previous
      previous = current
    end
    previous
  end
end
