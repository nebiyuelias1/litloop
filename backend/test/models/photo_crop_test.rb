require "test_helper"

class PhotoCropTest < ActiveSupport::TestCase
  test "a frame from a form becomes rounded fractions" do
    crop = PhotoCrop.normalize("x" => "0.25", "y" => "0", "width" => "0.3333333333", "height" => "0.5")

    assert_equal({ "x" => 0.25, "y" => 0.0, "width" => 0.333333, "height" => 0.5 }, crop)
  end

  test "symbol keys work too" do
    assert_equal 0.1, PhotoCrop.normalize(x: 0.1, y: 0.2, width: 0.5, height: 0.5)["x"]
  end

  test "a frame reaching past the photo is pulled back inside it" do
    crop = PhotoCrop.normalize("x" => "0.8", "y" => "0.9", "width" => "1.2", "height" => "0.5")

    assert_equal({ "x" => 0.0, "y" => 0.5, "width" => 1.0, "height" => 0.5 }, crop)
  end

  test "anything that isn't four non-negative numbers with a size is dropped" do
    assert_nil PhotoCrop.normalize(nil)
    assert_nil PhotoCrop.normalize({})
    assert_nil PhotoCrop.normalize("0.1,0.1,0.5,0.5")
    assert_nil PhotoCrop.normalize("x" => "0.1", "y" => "0.1", "width" => "0.5")
    assert_nil PhotoCrop.normalize("x" => "a", "y" => "0.1", "width" => "0.5", "height" => "0.5")
    assert_nil PhotoCrop.normalize("x" => "0.1", "y" => "0.1", "width" => "0", "height" => "0.5")
    assert_nil PhotoCrop.normalize("x" => "-0.1", "y" => "0.1", "width" => "0.5", "height" => "0.5")
    assert_nil PhotoCrop.normalize("x" => "NaN", "y" => "0.1", "width" => "0.5", "height" => "0.5")
    assert_nil PhotoCrop.normalize("x" => "Infinity", "y" => "0.1", "width" => "0.5", "height" => "0.5")
  end

  test "pixels cut a square on the photo, from the frame's shorter side" do
    crop = { "x" => 0.5, "y" => 0.25, "width" => 0.25, "height" => 0.5 }

    # 0.25 of 400 is 100 across, 0.5 of 300 is 150 down: a 100px square.
    assert_equal [ 200, 75, 100, 100 ], PhotoCrop.pixels(crop, 400, 300)
  end

  test "pixels stay on the photo whatever the rounding" do
    crop = { "x" => 0.999999, "y" => 0.999999, "width" => 0.999999, "height" => 0.999999 }

    assert_equal [ 0, 4, 3, 3 ], PhotoCrop.pixels(crop, 3, 7)
  end

  test "pixels are unknown without the photo's size" do
    crop = { "x" => 0, "y" => 0, "width" => 1, "height" => 1 }

    assert_nil PhotoCrop.pixels(crop, nil, nil)
    assert_nil PhotoCrop.pixels(crop, 0, 300)
    assert_nil PhotoCrop.pixels(nil, 400, 300)
  end
end
