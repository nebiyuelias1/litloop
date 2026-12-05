require "application_system_test_case"

class ShareTest < ApplicationSystemTestCase
  setup do
    @club = book_clubs(:one)
    @book_read = book_reads(:one)
  end

  test "share button uses the Hotwire Native share bridge instead of copying link" do
    visit book_club_path(@club)
    hero_share = "button[data-controller='share'][data-share-url-value$='/book_clubs/#{@club.id}']"
    assert_selector hero_share

    install_native_share_bridge!

    find(hero_share).click

    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 1, messages.length
    assert_equal "share", messages[0]["component"]
    assert_equal "link", messages[0]["event"]
    assert_equal @club.name, messages[0].dig("data", "title")
    assert_match %r{/book_clubs/#{@club.id}\z}, messages[0].dig("data", "url")
    assert_equal page.current_url, messages[0].dig("data", "metadata", "url")

    assert_no_text "Link copied"
  end

  test "share button uses navigator.share on browsers that support Web Share" do
    visit book_club_path(@club)
    hero_share = "button[data-controller='share'][data-share-url-value$='/book_clubs/#{@club.id}']"
    assert_selector hero_share

    page.execute_script(<<~JS)
      window.__webShares = [];
      Object.defineProperty(navigator, "share", {
        configurable: true,
        value: async (data) => { window.__webShares.push(data); }
      });
    JS

    find(hero_share).click

    assert_text "Shared"
    assert_no_text "Link copied"
    shares = page.evaluate_script("window.__webShares")
    assert_equal 1, shares.length
    assert_equal @club.name, shares[0]["title"]
    assert_match %r{/book_clubs/#{@club.id}\z}, shares[0]["url"]
  end

  test "share button falls back to copying link when neither native bridge nor Web Share is available" do
    visit book_club_path(@club)
    hero_share = "button[data-controller='share'][data-share-url-value$='/book_clubs/#{@club.id}']"
    assert_selector hero_share

    page.execute_script(<<~JS)
      window.__copied = [];
      Object.defineProperty(navigator, "share", { configurable: true, value: undefined });
      Object.defineProperty(navigator, "clipboard", {
        configurable: true,
        value: { writeText: async (text) => { window.__copied.push(text); } }
      });
    JS

    find(hero_share).click

    assert_text "Link copied"
    copied = page.evaluate_script("window.__copied")
    assert_equal 1, copied.length
    assert_match %r{/book_clubs/#{@club.id}\z}, copied[0]
  end

  test "share flyer dialog shares links and flyer image through the native bridge" do
    visit book_club_book_read_path(@club, @book_read)
    assert_selector "button[onclick*='share_flyer_dialog']"

    install_native_share_bridge!

    find("button[onclick*='share_flyer_dialog']").click
    assert_selector "#share_flyer_dialog[open]"

    within "#share_flyer_dialog" do
      find("button[aria-haspopup='true']").click
      find("button[data-action='click->share-flyer#shareLink']").click
    end

    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 1, messages.length
    assert_equal "share", messages[0]["component"]
    assert_equal "link", messages[0]["event"]
    assert_match %r{/book_clubs/#{@club.id}/book_reads/#{@book_read.id}\z}, messages[0].dig("data", "url")
    assert_no_text "Link copied"

    # Stub external QR/cover image loads so canvas drawing finishes immediately without network access.
    page.execute_script(<<~JS)
      const box = document.querySelector("#share_flyer_dialog [data-controller='share-flyer']");
      const ctrl = window.Stimulus.getControllerForElementAndIdentifier(box, "share-flyer");
      ctrl.loadImage = async () => null;
    JS

    within "#share_flyer_dialog" do
      find("button[data-action='click->share-flyer#share']").click
    end

    # Wait for async canvas drawing and bridge message delivery.
    Timeout.timeout(5) do
      loop do
        break if page.evaluate_script("window.__bridgeMessages.length") >= 2
        sleep 0.05
      end
    end

    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 2, messages.length
    assert_equal "share", messages[1]["component"]
    assert_equal "image", messages[1]["event"]
    assert_equal "meetup-story-flyer-#{@book_read.id}.png", messages[1].dig("data", "filename")
    assert messages[1].dig("data", "image").to_s.length > 100
  end

  private

  def install_native_share_bridge!
    page.execute_script(<<~JS)
      window.__bridgeMessages = [];
      Object.defineProperty(navigator, "share", { configurable: true, value: undefined });
      window.HotwireNative.web.setAdapter({
        platform: "android",
        supportedComponents: ["tab-bar", "navigation-bar", "session", "share"],
        supportsComponent(name) { return this.supportedComponents.includes(name); },
        receive(message) { window.__bridgeMessages.push(message); }
      });
    JS
  end
end
