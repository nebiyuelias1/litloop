require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "support page is public and shows how to reach us" do
    get support_path

    assert_response :success
    assert_select "h1", text: "Support"
    assert_select "a[href^=?]", "mailto:#{Rails.configuration.x.support_email}"
    assert_select "a[href=?]", privacy_path
    assert_select "#delete-account"
  end

  test "privacy policy points to the support contact" do
    get privacy_path

    assert_response :success
    assert_select "#contact + p a[href=?]", "mailto:#{Rails.configuration.x.support_email}"
    assert_select "#contact + p a[href=?]", support_path
  end
end
