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

  test "a genre's books open from the list or the pie" do
    past_read(Book.create!(title: "Sapiens", author: "Yuval Noah Harari", source_categories: [ "History" ]))
    past_read(Book.create!(title: "Disgrace", author: "J. M. Coetzee", source_categories: [ "Fiction" ]))
    visit book_club_path(@club, tab: "insights")

    within "#stats_genres" do
      assert_no_link "Sapiens"
      find("summary", text: "History").click
      assert_link "Sapiens"
      assert_selector "path[data-selected]", count: 1

      # Another slice closes the first; clicking it again closes it too.
      fiction = find(".viz-genre-pie path:not([data-selected])")
      fiction.click
      assert_link "Disgrace"
      assert_no_link "Sapiens"
      fiction.click
      assert_no_link "Disgrace"
      assert_no_selector "path[data-selected]"

      find("summary", text: "2 books have no genre yet").click
      assert_link "Things Fall Apart"
      find("summary", text: "History").click
      click_link "Sapiens"
    end
    assert_current_path book_path(Book.find_by!(title: "Sapiens"))
  end

  test "the whole map can be shown again after going back to a zoomed map" do
    visit book_club_path(@club, tab: "insights")
    full = view_box
    find("button[data-code=NG]").click
    assert_operator view_box_after_animation[2], :<, full[2]
    click_link "Things Fall Apart"
    assert_current_path(/\/books\//)

    page.go_back
    assert_selector "svg.countries-map"
    find("button[aria-label='Show the whole map']").click
    assert_equal full, view_box_after_animation
  end

  test "switching the period stays on the page, and a book still opens its own" do
    past_read(Book.create!(title: "Kintu", author: "Jennifer Makumbi", country_of_origin: "UG"), at: 2.years.ago)
    visit book_club_path(@club, tab: "insights")
    page.execute_script("window.samePage = true")

    year = 2.years.ago.year
    click_link year.to_s
    assert_text "Explored 1 country"
    assert_selector "a[aria-current=page]", text: year.to_s
    assert_includes current_url, "period=#{year}"
    assert evaluate_script("window.samePage"), "only the frame reloads"

    find("button[data-code=UG]").click
    click_link "Kintu"
    assert_current_path(/\/books\//)
    assert_text "Jennifer Makumbi"
  end

  test "month bars keep their proportions next to the peak's number" do
    book = Book.create!(title: "Kintu", author: "Jennifer Makumbi")
    year = 1.year.ago.year
    6.times { |i| past_read(book, at: Time.zone.local(year, 3, 1 + i, 12)) }
    5.times { |i| past_read(book, at: Time.zone.local(year, 4, 1 + i, 12)) }
    visit book_club_path(@club, tab: "insights", period: year)
    assert_selector "#stats_months"

    march, april = evaluate_script("[...document.querySelectorAll('#stats_months .bg-accent')].slice(2, 4).map((bar) => bar.getBoundingClientRect().height)")
    assert_in_delta 5 / 6.0, april / march, 0.03
  end

  test "a tiny country's tap area doesn't cover its shaded neighbours" do
    past_read(Book.create!(title: "Our Lady of the Nile", author: "Scholastique Mukasonga", country_of_origin: "RW"))
    past_read(Book.create!(title: "Kintu", author: "Jennifer Makumbi", country_of_origin: "UG"))
    visit book_club_path(@club, tab: "insights")
    assert_selector "svg path[data-code=UG]"

    # A phone-width map, where Rwanda's tap area reaches across Uganda.
    page.execute_script("document.querySelector('[data-controller=countries-map]').style.width = '330px'")
    sleep 0.2
    assert_equal "UG", code_at("path[data-code=UG]")
    assert_equal "RW", code_at("g[data-code=RW] .countries-map-dot")
  end

  test "the map leaves page keys alone and only drags while the button is held" do
    visit book_club_path(@club, tab: "insights")
    full = view_box

    assert_not key_handled?("ArrowDown"), "arrows scroll the page at world view"
    assert_not key_handled?("+", ctrlKey: true), "Ctrl and + is the browser's zoom"
    assert_not key_handled?("ArrowLeft", altKey: true), "Alt and Left is Back"

    # Pressed on the map, released outside it.
    pointer "pointerdown", x: 50, buttons: 1
    assert key_handled?("+")
    zoomed = view_box_after_animation
    assert_operator zoomed[2], :<, full[2]
    assert_selector "[data-native-prevent-pull-to-refresh] svg.countries-map"
    pointer "pointermove", x: 150, buttons: 0
    assert_equal zoomed, view_box
    assert key_handled?("ArrowDown")

    page.execute_script("document.querySelector('svg.countries-map').dispatchEvent(new WheelEvent('wheel', { deltaY: 50, bubbles: true, cancelable: true }))")
    assert_match(/scroll/i, evaluate_script("document.querySelector('[data-countries-map-target=hint]').textContent"))
  end

  private

  # The country a click at the element's centre would select.
  def code_at(selector)
    evaluate_script(<<~JS)
      (() => {
        const el = document.querySelector("svg.countries-map #{selector}");
        el.scrollIntoView({ block: "center" });
        const box = el.getBoundingClientRect();
        return document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2).closest("[data-code]")?.dataset.code;
      })()
    JS
  end

  # Presses a key on the focused map; true when the map took it.
  def key_handled?(key, **modifiers)
    options = { key: key, bubbles: true, cancelable: true, **modifiers }.to_json
    evaluate_script("!document.querySelector('[data-countries-map-target=viewport]').dispatchEvent(new KeyboardEvent('keydown', #{options}))")
  end

  def pointer(type, x:, buttons:)
    options = { pointerId: 1, pointerType: "mouse", button: 0, buttons: buttons, clientX: x, clientY: 50, bubbles: true }.to_json
    page.execute_script("document.querySelector('svg.countries-map').dispatchEvent(new PointerEvent('#{type}', #{options}))")
  end

  def past_read(book, at: 1.week.ago)
    BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: at, meetup_location: "Cafe")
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
