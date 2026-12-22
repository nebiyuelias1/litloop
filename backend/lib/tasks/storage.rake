namespace :storage do
  desc "Copy uploads from the server's disk to Cloudflare R2 and point their blobs at R2. Safe to re-run."
  task migrate_to_r2: :environment do
    abort "Set R2_UPLOADS_BUCKET (and the other R2_* variables) first." if ENV["R2_UPLOADS_BUCKET"].blank?

    remaining = ActiveStorage::Blob.where(service_name: "local").count
    puts "#{remaining} blobs on local disk"

    result = BlobMover.new(from: :local, to: :r2).call do |blob, outcome|
      puts "  #{outcome.to_s.tr("_", " ")}: #{blob.key} (#{blob.filename}, blob #{blob.id})"
    end

    puts "Done: #{result.moved} copied, #{result.already_there} were already on R2, " \
      "#{result.missing} missing from disk (left on local)"
  end

  desc "Compress photos stored before uploads were compressed, deleting the originals. Safe to re-run."
  task compress_images: :environment do
    result = StoredImageCompressor.new.call do |attachment, outcome|
      next if outcome == :skipped

      puts "  #{outcome}: #{attachment.record_type} #{attachment.record_id} #{attachment.name} (blob #{attachment.blob_id})"
    end

    puts "Done: #{result.compressed} compressed, #{result.skipped} already small or not compressible, " \
      "#{result.failed} missing or unreadable (left as they were)"
  end
end
