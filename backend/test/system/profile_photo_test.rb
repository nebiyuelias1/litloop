require "application_system_test_case"

class ProfilePhotoTest < ApplicationSystemTestCase
  setup do
    @me = users(:one)
    login_as @me
  end

  test "a picked photo opens the crop editor, and the framed square is what saves" do
    visit edit_user_registration_path
    attach_file "user[photo]", file_fixture("thirds.png"), make_visible: true

    within "#photo-crop-dialog" do
      assert_selector "[data-photo-crop-target=image]:not(.invisible)"
      # thirds.png is 300x200. It opens on its centre, the whole height in
      # frame; zooming in twice reaches the closest zoom, a 128px square.
      2.times { find("button[aria-label='Zoom in']").click }
      assert_selector "button[aria-label='Zoom in'][disabled]"
      click_on "Done"
    end

    assert_no_selector "#photo-crop-dialog[open]"
    assert_text "Not saved yet. Save profile to keep it."
    assert_selector "[data-avatar-picker-target=preview]:not(.hidden)"
    click_on "Save profile"
    assert_text "Profile saved."

    crop = @me.reload.photo_crop
    assert @me.photo.attached?
    # Zoomed about the centre (150, 100): a 128px square from (86, 36).
    { "x" => 86 / 300.0, "y" => 36 / 200.0, "width" => 128 / 300.0, "height" => 128 / 200.0 }.each do |key, value|
      assert_in_delta value, crop[key], 0.001, key
    end
  end

  test "closing the crop editor drops the picked photo" do
    visit edit_user_registration_path
    attach_file "user[photo]", file_fixture("thirds.png"), make_visible: true

    within("#photo-crop-dialog") { click_on "Cancel" }

    assert_no_selector "#photo-crop-dialog[open]"
    assert_selector "[data-avatar-picker-target=preview].hidden", visible: :all
    assert_selector("input[name='user[photo]']", visible: :all) { |input| input.value.empty? }
    assert_no_text "Not saved yet"
  end

  test "the photo moves with a drag and the arrow keys" do
    visit edit_user_registration_path
    attach_file "user[photo]", file_fixture("thirds.png"), make_visible: true
    stage = find("#photo-crop-dialog [data-photo-crop-target=stage]")
    assert_selector "#photo-crop-dialog [data-photo-crop-target=image]:not(.invisible)"

    # Dragging the photo right shows more of its left side.
    page.driver.browser.action.move_to(stage.native).click_and_hold.move_by(40, 0).release.perform
    # Zoomed in, there's room above and below too: look further down.
    find("#photo-crop-dialog button[aria-label='Zoom in']").click
    stage.send_keys(:arrow_down)
    within("#photo-crop-dialog") { click_on "Done" }
    click_on "Save profile"
    assert_text "Profile saved."

    crop = @me.reload.photo_crop
    assert_operator crop["x"], :<, 50 / 300.0
    assert_operator crop["y"], :>, 0
  end

  test "the saved photo can be reframed, and opens whole from the profile" do
    skip "libvips isn't installed" unless vips_available?

    @me.update!(photo: Rack::Test::UploadedFile.new(file_fixture("thirds.png"), "image/png"))
    visit edit_user_registration_path

    click_on "Adjust"
    within "#photo-crop-dialog" do
      assert_selector "[data-photo-crop-target=image]:not(.invisible)"
      find("button[aria-label='Zoom in']").click
      click_on "Done"
    end
    click_on "Save profile"
    assert_text "Profile saved."
    assert_in_delta 160 / 200.0, @me.reload.photo_crop["height"], 0.001

    visit profile_path
    find("button[aria-label=\"View #{@me}'s photo\"]").click
    within "#profile-photo-dialog[open]" do
      assert_selector "h2", text: @me.to_s
      image = find("img[alt=\"#{@me}'s profile photo\"]")
      assert page.evaluate_script("arguments[0].complete && arguments[0].naturalWidth", image) == 300
    end
  end

  test "another member's photo opens whole from their profile" do
    other = users(:two)
    other.update!(photo: Rack::Test::UploadedFile.new(file_fixture("thirds.png"), "image/png"))
    visit user_path(other)

    find("button[aria-label=\"View #{other}'s photo\"]").click
    within "#profile-photo-dialog[open]" do
      assert_selector "h2", text: other.to_s
      assert_selector "img[alt=\"#{other}'s profile photo\"]"
      assert_no_link "Change photo"
    end
    find("#profile-photo-dialog button[aria-label='Close dialog']").click
    assert_no_selector "#profile-photo-dialog[open]"
  end

  private

  def vips_available?
    require "vips"
    true
  rescue LoadError
    false
  end
end
