require "application_system_test_case"

class ClubWrappedSystemTest < ApplicationSystemTestCase
  setup do
    # Before the book_reads(:one) fixture's meetup, which would add a third.
    travel_to Time.zone.local(2026, 12, 10, 12)
    @club = book_clubs(:one)
    [ Time.zone.local(2026, 3, 7, 18), Time.zone.local(2026, 4, 4, 18) ].each do |time|
      book = Book.create!(title: "Book #{time.month}", author: "Someone", page_count: 100)
      BookRead.new(book: book, book_club: @club, host: users(:one), meetup_time: time, meetup_location: "Cafe").save!(validate: false)
    end
  end

  test "stepping through the story with taps and keys" do
    open_wrapped

    assert_selector "section[data-kind=intro]", text: @club.name
    find("button[aria-label=Next]").click
    assert_selector "section[data-kind=totals]", text: "You met 2 times"
    assert_no_selector "section[data-kind=intro]"

    find("body").send_keys(:arrow_right)
    find("body").send_keys(:arrow_right)
    assert_selector "section[data-kind=summary]", text: "200"
    assert_button "Save image"

    # The last slide stays put; back goes back.
    find("button[aria-label=Next]").click
    assert_selector "section[data-kind=summary]"
    find("button[aria-label=Previous]").click
    assert_selector "section[data-kind=rhythm]"

    # Sound can be muted, and the choice is remembered.
    find("button[aria-label=Sound][aria-pressed=true]").click
    assert_selector "button[aria-label=Sound][aria-pressed=false]"
    visit book_club_wrapped_path(@club, 2026)
    assert_selector "button[aria-label=Sound][aria-pressed=false]"
    find("button[aria-label=Sound]").click
    assert_selector "button[aria-label=Sound][aria-pressed=true]"

    find("body").send_keys(:escape)
    assert_current_path book_club_path(@club, tab: "insights")
  end

  test "Space presses a focused button instead of turning the page" do
    open_wrapped
    page.execute_script("document.querySelector('button[aria-label=Sound]').focus()")
    page.driver.browser.action.send_keys(:space).perform

    assert_selector "button[aria-label=Sound][aria-pressed=false]"
    assert_selector "section[data-kind=intro]"
  end

  test "a mouse swipe across both tap zones turns one page, however slow the device" do
    open_wrapped
    page.execute_script(<<~JS)
      const story = #{controller("wrapped")};
      window.__clicked = false;
      document.addEventListener("click", () => (window.__clicked = true));
      // Holds up the click that follows the swipe, like a slow device.
      const forward = story.forward.bind(story);
      story.forward = () => {
        forward();
        const until = performance.now() + 600;
        while (performance.now() < until);
      };
    JS
    zone = find("button[aria-label=Next]").native
    page.driver.browser.action.move_to(zone, 100, 0).click_and_hold.move_by(-350, 0).release.perform

    Timeout.timeout(Capybara.default_max_wait_time * 5) { sleep 0.05 until page.evaluate_script("window.__clicked") }
    assert_selector "section[data-kind=totals]"

    # The keyboard still works after a swipe.
    page.execute_script("#{controller("wrapped")}.zoneTargets[1].focus()")
    page.driver.browser.action.send_keys(:enter).perform
    assert_selector "section[data-kind=rhythm]"
  end

  # Browsers don't let pointerdown start sound for touch. Chrome makes up for it
  # later and iOS doesn't, so check the events, not just that music plays.
  test "a tap on a touch screen starts the music from an event that may" do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
    open_wrapped
    page.execute_script(<<~JS)
      const audio = #{controller("wrapped")}.audio;
      const start = audio.start.bind(audio);
      window.__startedBy = [];
      audio.start = () => { window.__startedBy.push(window.event?.type); return start(); };
    JS
    touch("touchStart", [ 800, 700 ])
    touch("touchEnd")

    # On a slow machine the tap can count as a hold, which starts it just the same.
    Timeout.timeout(Capybara.default_max_wait_time * 5) do
      sleep 0.05 until page.evaluate_script("window.__startedBy.length").positive?
    end
    assert_equal "pointerup", page.evaluate_script("window.__startedBy[0]")
    assert_equal "running", page.evaluate_script("#{controller("wrapped")}.audio.ctx.state")
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "a second finger during a hold doesn't leave the story paused" do
    open_wrapped
    states = page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      const story = #{controller("wrapped")};
      const [back, next] = story.zoneTargets;
      story.zoneTargets.forEach((zone) => (zone.setPointerCapture = () => {})); // these pointers aren't real
      const send = (zone, type, pointerId) =>
        zone.dispatchEvent(new PointerEvent(type, { pointerId, isPrimary: pointerId === 1, clientX: 5, clientY: 5 }));
      send(next, "pointerdown", 1);
      setTimeout(() => {
        const held = story.paused;
        send(back, "pointerdown", 2);
        send(next, "pointerup", 1);
        send(back, "pointerup", 2);
        done([held, story.paused]);
      }, 300);
    JS
    assert_equal [ true, false ], states
  end

  test "time in a background tab doesn't count toward the slide" do
    open_wrapped(autoplay: true)
    index = page.evaluate_script(<<~JS)
      (() => {
        const story = #{controller("wrapped")};
        cancelAnimationFrame(story.frame); // browsers stop frames in the background
        story.last = performance.now() - 60000;
        document.dispatchEvent(new Event("visibilitychange"));
        story.tick(performance.now());
        return story.index;
      })()
    JS
    assert_equal 0, index
  end

  test "every slide fits short screens" do
    BookRead.where(book_club: @club).where.associated(:book).includes(:book).each_with_index do |read, i|
      read.book.update_columns(first_published_year: 1915 + i * 50, page_count: 100 + i * 900) # fixtures aren't in the search index
      [ users(:one), users(:two) ].each { |user| Rating.find_or_create_by!(user: user, book: read.book) { |r| r.score = 5 } }
    end
    BookClubMember.find_or_create_by!(user: users(:two), book_club: @club)
    # Enough genres for the longest list: five and "Other".
    genres = [ [ "Historical fiction", "Mystery", "Romance" ], [ "Biography", "Philosophy", "Law" ] ]
    Book.where("title LIKE 'Book %'").order(:id).zip(genres) { |book, categories| book.update!(source_categories: categories) }

    [ [ 667, 375 ], [ 375, 600 ] ].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
      open_wrapped
      cut_off = page.evaluate_script(<<~JS)
        (() => {
          const story = #{controller("wrapped")};
          return story.slideTargets.map((slide, i) => {
            story.show(i);
            const { paddingTop, paddingBottom } = getComputedStyle(slide);
            const room = slide.clientHeight - parseFloat(paddingTop) - parseFloat(paddingBottom);
            const content = slide.querySelector(":scope > .relative").offsetHeight;
            return [slide.dataset.kind, content, room];
          }).filter(([, content, room]) => content > room);
        })()
      JS
      assert_empty cut_off, "cut off at #{width}x#{height}"
      assert_selector "section[data-kind=loved]", visible: :all
      assert_selector "section[data-kind=timeline]", visible: :all
      assert_selector "section[data-kind=genres] li", count: 6, visible: :all
      assert_selector "section[data-kind=lengths]", visible: :all
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "the image breaks long names without spaces" do
    open_wrapped
    widest, text = page.evaluate_script(<<~JS)
      (() => {
        const ctx = document.createElement("canvas").getContext("2d");
        ctx.font = "900 96px sans-serif";
        const lines = #{controller("wrapped-share")}.wrap(ctx, "读".repeat(25), 888);
        return [Math.max(...lines.map((line) => ctx.measureText(line).width)), lines.join("")];
      })()
    JS
    assert_operator widest, :<=, 888
    assert_equal "读" * 25, text
  end

  test "the image carries the logo" do
    open_summary
    logo_pixels = page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      const share = #{controller("wrapped-share")};
      const pixels = async () => {
        const canvas = await share.draw();
        return canvas.getContext("2d").getImageData(96, 1730, 276, 100).data;
      };
      (async () => {
        const withLogo = await pixels();
        share.logo = () => {};
        const without = await pixels();
        done(withLogo.filter((value, i) => value !== without[i]).length);
      })();
    JS
    assert_operator logo_pixels, :>, 1000
  end

  test "the apps save and share the image natively" do
    open_summary
    install_app!(share: true)

    click_on "Save image"
    assert_text "Image saved"
    click_on "Share"
    assert_equal %w[save image], bridge_events(2)
    assert_empty page.evaluate_script("window.__downloads")
  end

  test "an app build that can't share images says so, and never downloads" do
    open_summary
    install_app!(share: false)

    click_on "Save image"
    assert_text "Couldn't make the image"
    click_on "Share"
    assert_text "Link copied"
    assert_empty page.evaluate_script("window.__downloads")
  end

  private

  def controller(name)
    "window.Stimulus.getControllerForElementAndIdentifier(document.querySelector('[data-controller=#{name}]'), '#{name}')"
  end

  def open_wrapped(autoplay: false)
    visit book_club_wrapped_path(@club, 2026)
    assert_selector "section[data-kind=intro]", visible: :all
    Timeout.timeout(Capybara.default_max_wait_time * 5) do
      sleep 0.05 until page.evaluate_script("Boolean(window.Stimulus && #{controller("wrapped")} && #{controller("wrapped-share")})")
    end
    # Slides move on by themselves, which a slow machine would run into.
    page.execute_script("const story = #{controller("wrapped")}; story.autoplay = false; story.show(0)") unless autoplay
  end

  def touch(type, *points)
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type:, touchPoints: points.map { |x, y| { x:, y: } })
  end

  def open_summary
    open_wrapped
    page.execute_script("const story = #{controller("wrapped")}; story.show(story.slideTargets.length - 1)")
    assert_button "Save image"
  end

  # Pretends to be the Android app, with or without the share component, and
  # records what reaches the bridge and any attempt to download a data: link.
  def install_app!(share:)
    page.execute_script(<<~JS, share)
      const share = arguments[0];
      window.__events = [];
      window.__downloads = [];
      document.documentElement.setAttribute("data-hotwire-native", "");
      HTMLAnchorElement.prototype.click = function () { window.__downloads.push(this.download); };
      Object.defineProperty(navigator, "share", { configurable: true, value: undefined });
      Object.defineProperty(navigator, "canShare", { configurable: true, value: undefined });
      Object.defineProperty(navigator, "clipboard", { configurable: true, value: { writeText: async () => {} } });
      if (!share) return;
      window.HotwireNative.web.setAdapter({
        platform: "android",
        supportedComponents: ["share"],
        supportsComponent(name) { return name === "share"; },
        receive(message) {
          window.__events.push(message.event);
          const status = { save: "saved", image: "shared" }[message.event];
          setTimeout(() => window.HotwireNative.web.receive({ ...message, data: { status } }), 0);
        }
      });
    JS
  end

  def bridge_events(count)
    Timeout.timeout(Capybara.default_max_wait_time * 5) do
      sleep 0.05 until page.evaluate_script("window.__events.length") >= count
    end
    page.evaluate_script("window.__events")
  end
end
