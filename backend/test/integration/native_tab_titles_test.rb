require "test_helper"

# The apps keep no translations: they label their tab bars with the names Rails
# sends along with the tab-bar message, in the language the page rendered in.
class NativeTabTitlesTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  NATIVE = { "User-Agent" => "LitLoop iOS/1.0 Hotwire Native iOS; bridge-components: [tab-bar session]" }.freeze
  TAB_KEYS = %w[home library clubs profile].freeze

  # Past the first-run tour, as the tabs are once someone has used the app.
  setup { cookies[:onboarded] = "1" }

  def tab_bar_titles
    element = css_select("[data-controller='bridge--tab-bar']").first
    assert element, "expected a bridge--tab-bar element"
    JSON.parse(element["data-bridge--tab-bar-titles-value"])
  end

  test "pages tell the apps the tab names in English by default" do
    get library_path, headers: NATIVE

    assert_equal(
      { "home" => "Home", "library" => "Library", "clubs" => "Clubs", "profile" => "Profile" },
      tab_bar_titles
    )
  end

  test "they follow the page's language" do
    get library_path(locale: "am"), headers: NATIVE

    assert_equal(
      { "home" => "መነሻ ገጽ", "library" => "ቤተ መፃህፍት", "clubs" => "ክለቦች", "profile" => "መገለጫ" },
      tab_bar_titles
    )
  end

  # The tabs load plain paths like /library, so the saved language is all they have.
  test "a member's saved language names the tabs of pages opened without ?locale" do
    users(:one).update_column(:locale, "zh-TW")
    sign_in users(:one)

    get library_path, headers: NATIVE

    assert_equal %w[首頁 圖書館 俱樂部 個人資料], tab_bar_titles.values_at(*TAB_KEYS)
  end

  # The language menu on a tab's page: the apps rebuild their tabs, and every
  # page they reload (this one included) names the tabs in the new language.
  test "choosing a language names the tabs in it on the pages the apps rebuild from" do
    sign_in users(:one)

    get library_path(locale: "zh-CN", choose_locale: 1), headers: NATIVE.dup
    follow_redirect!(headers: NATIVE.dup)
    assert_select "[data-controller='bridge--session']"
    assert_equal %w[首页 图书馆 俱乐部 个人资料], tab_bar_titles.values_at(*TAB_KEYS)

    get book_clubs_path, headers: NATIVE.dup
    assert_equal %w[首页 图书馆 俱乐部 个人资料], tab_bar_titles.values_at(*TAB_KEYS)
  end

  test "every locale names every tab, so the apps never show a blank one" do
    I18n.available_locales.each do |locale|
      get library_path(locale: locale), headers: NATIVE

      titles = tab_bar_titles
      assert_equal TAB_KEYS, titles.keys, locale
      assert titles.values.all?(&:present?), locale
    end
  end

  test "the tour and the account pages send them too" do
    get onboarding_path(locale: "am"), headers: NATIVE
    assert_equal "መነሻ ገጽ", tab_bar_titles["home"]

    get new_user_session_path(locale: "am"), headers: NATIVE
    assert_equal "መነሻ ገጽ", tab_bar_titles["home"]
  end

  test "the website has no tab bar message" do
    get library_path
    assert_select "[data-controller='bridge--tab-bar']", 0
  end
end
