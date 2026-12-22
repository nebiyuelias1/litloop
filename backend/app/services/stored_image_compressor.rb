# Compresses photos stored before uploads were compressed on the way in (see
# CompressedImageAttachment). Each is re-encoded the way a new upload would
# be, its attachment is pointed at the smaller copy, and the original is
# deleted.
#
# Safe to re-run: a photo that's already WebP and within its size is left
# alone, as is one that wouldn't come out smaller. GIFs keep their
# animation and aren't touched. A file that's missing or can't be decoded
# is skipped and doesn't stop the others.
class StoredImageCompressor
  MODELS = [ User, BookClub ].freeze

  Result = Struct.new(:compressed, :skipped, :failed, keyword_init: true)

  # Yields each attachment with what happened to it: :compressed, :skipped
  # or :failed.
  def call
    result = Result.new(compressed: 0, skipped: 0, failed: 0)

    MODELS.each do |model|
      model.compressed_image_attachments.each do |name, max_dimension|
        ActiveStorage::Attachment.includes(:blob)
          .where(record_type: model.name, name: name).find_each do |attachment|
          outcome = compress(attachment, max_dimension)
          result[outcome] += 1
          yield attachment, outcome if block_given?
        end
      end
    end

    result
  end

  private

  def compress(attachment, max_dimension)
    original = attachment.blob
    return :skipped unless ImageCompressor::COMPRESSIBLE_TYPES.include?(original.content_type)

    compressed = original.open do |file|
      image = Vips::Image.new_from_file(file.path)
      next if original.content_type == "image/webp" && [ image.width, image.height ].max <= max_dimension

      ImageCompressor.compress(file.path, max_dimension:)
    end
    return :skipped if compressed.nil? || compressed.size >= original.byte_size

    replacement = ActiveStorage::Blob.create_and_upload!(io: compressed,
      filename: "#{original.filename.base.presence || "photo"}.webp", content_type: "image/webp")
    attachment.update!(blob: replacement)
    original.purge unless original.attachments.exists?
    :compressed
  rescue ActiveStorage::FileNotFoundError, Vips::Error
    :failed
  end
end
