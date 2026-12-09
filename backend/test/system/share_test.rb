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

    install_native_share_bridge!(image_reply: "shared")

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

    stub_flyer_image_loads!

    within "#share_flyer_dialog" do
      find("button[data-action='click->share-flyer#share']").click
    end

    wait_for_bridge_messages(2)

    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 2, messages.length
    assert_equal "share", messages[1]["component"]
    assert_equal "image", messages[1]["event"]
    assert_equal "meetup-story-flyer-#{@book_read.id}.png", messages[1].dig("data", "filename")
    assert messages[1].dig("data", "image").to_s.length > 100
    assert_no_text "Failed to generate flyer."
    assert_selector "#share_flyer_dialog button[data-action='click->share-flyer#share']:not([disabled])"
  end

  test "share flyer shows an error when the app reports the native image share failed" do
    open_flyer_dialog_in_app(image_reply: "failed")

    within "#share_flyer_dialog" do
      find("button[data-action='click->share-flyer#share']").click
    end

    assert_text "Failed to generate flyer."
    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 1, messages.length
    assert_equal "image", messages[0]["event"]
  end

  test "download flyer in the app saves the image natively" do
    open_flyer_dialog_in_app(save_reply: "saved")

    find("#share_flyer_dialog button[data-action='click->share-flyer#download']").click

    wait_for_bridge_messages(1)
    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal "save", messages[0]["event"]
    assert_equal "meetup-story-flyer-#{@book_read.id}.png", messages[0].dig("data", "filename")
    assert_text "Flyer downloaded successfully!"
    assert_no_text "Failed to generate flyer."
  end

  test "download flyer shows an error when the app reports the native save failed" do
    open_flyer_dialog_in_app(save_reply: "failed")

    find("#share_flyer_dialog button[data-action='click->share-flyer#download']").click

    assert_text "Failed to generate flyer."
    assert_no_text "Flyer downloaded successfully!"
    messages = page.evaluate_script("window.__bridgeMessages")
    assert_equal 1, messages.length
    assert_equal "save", messages[0]["event"]
  end

  test "download flyer in an older native app without share bridge avoids data URL link click" do
    visit book_club_book_read_path(@club, @book_read)
    page.execute_script(<<~JS)
      document.documentElement.setAttribute("data-hotwire-native", "");
      window.__anchorClicks = [];
      const origClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function() {
        window.__anchorClicks.push(this.href);
        return origClick.apply(this, arguments);
      };
    JS

    find("button[onclick*='share_flyer_dialog']").click
    assert_selector "#share_flyer_dialog[open]"
    stub_flyer_image_loads!

    find("#share_flyer_dialog button[data-action='click->share-flyer#download']").click

    assert_text "Failed to generate flyer."
    assert_equal [], page.evaluate_script("window.__anchorClicks")
  end

  private

  def open_flyer_dialog_in_app(image_reply: nil, save_reply: nil)
    visit book_club_book_read_path(@club, @book_read)
    install_native_share_bridge!(image_reply: image_reply, save_reply: save_reply)
    find("button[onclick*='share_flyer_dialog']").click
    assert_selector "#share_flyer_dialog[open]"
    stub_flyer_image_loads!
  end

  # Stub external QR/cover image loads so canvas drawing finishes immediately without network access.
  def stub_flyer_image_loads!
    page.execute_script(<<~JS)
      const box = document.querySelector("#share_flyer_dialog [data-controller='share-flyer']");
      const ctrl = window.Stimulus.getControllerForElementAndIdentifier(box, "share-flyer");
      ctrl.loadImage = async () => null;
    JS
  end

  # Wait for async canvas drawing and bridge message delivery.
  def wait_for_bridge_messages(count)
    Timeout.timeout(5) do
      loop do
        break if page.evaluate_script("window.__bridgeMessages.length") >= count
        sleep 0.05
      end
    end
  end

  # image_reply / save_reply: the status the fake app sends back ("shared"/"saved"/"failed"), or nil for no reply.
  def install_native_share_bridge!(image_reply: nil, save_reply: nil)
    page.execute_script(<<~JS, image_reply, save_reply)
      window.__bridgeMessages = [];
      const imageReply = arguments[0];
      const saveReply = arguments[1];
      document.documentElement.setAttribute("data-hotwire-native", "");
      Object.defineProperty(navigator, "share", { configurable: true, value: undefined });
      window.HotwireNative.web.setAdapter({
        platform: "android",
        supportedComponents: ["tab-bar", "navigation-bar", "session", "share"],
        supportsComponent(name) { return this.supportedComponents.includes(name); },
        receive(message) {
          window.__bridgeMessages.push(message);
          if (message.event === "image" && imageReply) {
            setTimeout(() => window.HotwireNative.web.receive({ ...message, data: { status: imageReply } }), 0);
          } else if (message.event === "save" && saveReply) {
            setTimeout(() => window.HotwireNative.web.receive({ ...message, data: { status: saveReply } }), 0);
          }
        }
      });
    JS
  end
end
