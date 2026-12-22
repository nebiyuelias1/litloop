require "test_helper"

class BlobMoverTest < ActiveSupport::TestCase
  setup do
    @roots = { "disk_a" => Dir.mktmpdir, "disk_b" => Dir.mktmpdir }
    @services = ActiveStorage::Blob.services
    ActiveStorage::Blob.services = ActiveStorage::Service::Registry.new(
      @roots.transform_values { |root| { service: "Disk", root: root } }
    )
  end

  teardown do
    ActiveStorage::Blob.services = @services
    @roots.each_value { |root| FileUtils.rm_rf(root) }
  end

  def upload(body, service: "disk_a")
    ActiveStorage::Blob.create_and_upload!(io: StringIO.new(body), filename: "photo.jpg",
      content_type: "image/jpeg", service_name: service)
  end

  def mover = BlobMover.new(from: :disk_a, to: :disk_b)

  test "copies each blob's file and points the blob at the new service" do
    blob = upload("cover")
    elsewhere = upload("other", service: "disk_b")

    result = mover.call

    assert_equal 1, result.moved
    blob.reload
    assert_equal "disk_b", blob.service_name
    assert_equal "cover", blob.download
    assert ActiveStorage::Blob.services.fetch("disk_a").exist?(blob.key), "the source file stays as a fallback"
    assert_equal "other", elsewhere.reload.download
  end

  test "re-running moves nothing more, and a file already on the target isn't uploaded again" do
    blob = upload("cover")
    ActiveStorage::Blob.services.fetch("disk_b").upload(blob.key, StringIO.new("cover"))

    assert_equal [ 0, 1 ], mover.call.to_h.values_at(:moved, :already_there)
    assert_equal [ 0, 0 ], mover.call.to_h.values_at(:moved, :already_there)
    assert_equal "disk_b", blob.reload.service_name
  end

  test "a blob whose file is gone is skipped, stays on the source, and doesn't stop the rest" do
    gone = upload("gone")
    ActiveStorage::Blob.services.fetch("disk_a").delete(gone.key)
    kept = upload("kept")
    seen = []

    result = mover.call { |blob, outcome| seen << [ blob.id, outcome ] }

    assert_equal [ 1, 1 ], result.to_h.values_at(:moved, :missing)
    assert_equal [ [ gone.id, :missing ], [ kept.id, :moved ] ], seen
    assert_equal "disk_a", gone.reload.service_name
    assert_equal "disk_b", kept.reload.service_name
  end

  test "a file that doesn't match its checksum stops the run and stays on the source" do
    blob = upload("cover")
    File.write(ActiveStorage::Blob.services.fetch("disk_a").path_for(blob.key), "corrupt")

    assert_raises(ActiveStorage::IntegrityError) { mover.call }
    assert_equal "disk_a", blob.reload.service_name
    assert_not ActiveStorage::Blob.services.fetch("disk_b").exist?(blob.key)
  end
end
