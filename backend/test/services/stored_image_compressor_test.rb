require "test_helper"

class StoredImageCompressorTest < ActiveSupport::TestCase
  # Stores the file as-is, the way uploads were stored before compression.
  def store_original(record, name, upload)
    blob = ActiveStorage::Blob.create_and_upload!(io: File.open(upload.path),
      filename: upload.original_filename, content_type: upload.content_type)
    record.public_send(name).attach(blob)
    blob
  end

  test "stored originals are replaced by compressed copies and deleted" do
    user = users(:one)
    club = BookClub.create!(name: "Old Club", owner: user)
    originals = [
      store_original(user, :photo, uploaded_image(1500, 1500)),
      store_original(club, :photo, uploaded_image(800, 800, format: "png", content_type: "image/png")),
      store_original(club, :cover_photo, uploaded_image(3000, 1500))
    ]

    result = StoredImageCompressor.new.call

    assert_equal 3, result.compressed
    originals.each { |blob| assert_not ActiveStorage::Blob.exists?(blob.id) }
    assert_equal "image/webp", user.reload.photo.content_type
    cover = Vips::Image.new_from_buffer(club.reload.cover_photo.download, "")
    assert_equal [ 1600, 800 ], [ cover.width, cover.height ]
  end

  test "re-running leaves already compressed photos alone" do
    users(:one).update!(photo: uploaded_image(900, 900))
    blob_id = users(:one).photo.blob.id

    result = StoredImageCompressor.new.call

    assert_equal 1, result.skipped
    assert_equal blob_id, users(:one).reload.photo.blob.id
  end

  test "GIFs and missing or unreadable files are left as they were" do
    gif = store_original(users(:one), :photo, uploaded_image(64, 64, format: "gif", content_type: "image/gif"))
    club = BookClub.create!(name: "Broken Club", owner: users(:one))
    broken = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("\xFF\xD8\xFF\xE0broken".b * 20),
      filename: "broken.jpg", content_type: "image/jpeg")
    club.photo.attach(broken)
    missing = store_original(users(:two), :photo, uploaded_image(600, 600))
    missing.service.delete(missing.key)

    result = StoredImageCompressor.new.call

    assert_equal [ 0, 1, 2 ], [ result.compressed, result.skipped, result.failed ]
    [ gif, broken, missing ].each { |blob| assert ActiveStorage::Blob.exists?(blob.id) }
  end
end
