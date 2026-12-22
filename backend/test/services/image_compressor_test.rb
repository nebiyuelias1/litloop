require "test_helper"

class ImageCompressorTest < ActiveSupport::TestCase
  test "a large JPEG comes back as a smaller WebP that fits the limit" do
    upload = uploaded_image(2400, 1600)

    result = ImageCompressor.call(upload, max_dimension: 512, max_input_size: 50.megabytes)

    assert_equal "image/webp", result[:content_type]
    assert_match(/\.webp\z/, result[:filename])
    compressed = Vips::Image.new_from_file(result[:io].path)
    assert_equal [ 512, 341 ], [ compressed.width, compressed.height ]
    assert_operator result[:io].size, :<, upload.size
  end

  test "PNG and WebP uploads are compressed too" do
    [ [ "png", "image/png" ], [ "webp", "image/webp" ] ].each do |format, type|
      result = ImageCompressor.call(uploaded_image(800, 800, format:, content_type: type),
        max_dimension: 512, max_input_size: 50.megabytes)

      assert_equal "image/webp", result[:content_type], format
    end
  end

  test "a small image isn't scaled up" do
    result = ImageCompressor.call(uploaded_image(100, 80), max_dimension: 512, max_input_size: 5.megabytes)

    compressed = Vips::Image.new_from_file(result[:io].path)
    assert_equal [ 100, 80 ], [ compressed.width, compressed.height ]
  end

  test "the type comes from the bytes, not the browser's claim" do
    upload = uploaded_image(600, 400, format: "png", content_type: "text/plain")

    assert_equal "image/webp", ImageCompressor.call(upload, max_dimension: 512, max_input_size: 5.megabytes)[:content_type]
  end

  test "non-images, GIFs and oversized files pass through for validation to judge" do
    text = Rack::Test::UploadedFile.new(file_fixture("notes.txt"), "text/plain")
    gif = uploaded_image(64, 64, format: "gif", content_type: "image/gif")
    big = uploaded_image(600, 400)

    assert_same text, ImageCompressor.call(text, max_dimension: 512, max_input_size: 5.megabytes)
    assert_same gif, ImageCompressor.call(gif, max_dimension: 512, max_input_size: 5.megabytes)
    assert_same big, ImageCompressor.call(big, max_dimension: 512, max_input_size: big.size - 1)
  end

  test "blobs and signed ids are left alone" do
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("x"), filename: "a.png", content_type: "image/png")

    assert_same blob, ImageCompressor.call(blob, max_dimension: 512, max_input_size: 5.megabytes)
    assert_equal blob.signed_id, ImageCompressor.call(blob.signed_id, max_dimension: 512, max_input_size: 5.megabytes)
  end

  test "an image that can't be decoded is reported as unreadable" do
    file = Tempfile.new([ "broken", ".jpg" ])
    file.binmode
    file.write("\xFF\xD8\xFF\xE0not really a jpeg".b * 20)
    file.flush

    result = ImageCompressor.call(Rack::Test::UploadedFile.new(file.path, "image/jpeg"),
      max_dimension: 512, max_input_size: 5.megabytes)

    assert_same ImageCompressor::UNREADABLE, result
  end
end
