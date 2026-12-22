require "image_processing/vips"

# Shrinks a freshly uploaded photo before Active Storage stores it, so the
# original (often a multi-megabyte phone photo) never reaches storage.
#
# JPEG, PNG and WebP uploads are scaled down to fit within max_dimension
# (never up), turned upright, stripped of metadata such as GPS location, and
# re-encoded as WebP. Anything else passes through untouched so the model's
# own validations can turn it away: other types, files over max_input_size,
# and GIFs, which would lose their animation.
#
# Returns what to hand to the attachment: the compressed image as an
# { io:, filename:, content_type: } hash, the attachable unchanged, or
# UNREADABLE when it claims to be an image but can't be decoded.
class ImageCompressor
  COMPRESSIBLE_TYPES = %w[image/jpeg image/png image/webp].freeze
  QUALITY = 80
  UNREADABLE = Object.new.freeze

  def self.call(...) = new(...).call

  # The re-encoding itself, for a file on disk. Returns a Tempfile.
  def self.compress(path, max_dimension:)
    ImageProcessing::Vips
      .source(path)
      .resize_to_limit(max_dimension, max_dimension)
      .convert("webp")
      .saver(Q: QUALITY, strip: true)
      .call
  end

  def initialize(attachable, max_dimension:, max_input_size:)
    @attachable = attachable
    @max_dimension = max_dimension
    @max_input_size = max_input_size
  end

  def call
    return @attachable unless upload? && @attachable.size <= @max_input_size
    return @attachable unless COMPRESSIBLE_TYPES.include?(detected_content_type)

    {
      io: self.class.compress(@attachable.tempfile.path, max_dimension: @max_dimension),
      filename: "#{File.basename(@attachable.original_filename.to_s, ".*").presence || "photo"}.webp",
      content_type: "image/webp"
    }
  rescue Vips::Error
    UNREADABLE
  end

  private

  # Form uploads (and fixture_file_upload in tests). Blobs, signed ids and
  # io hashes are already where they're going and are left alone.
  def upload?
    @attachable.respond_to?(:tempfile) && @attachable.respond_to?(:original_filename)
  end

  # From the bytes, not the browser's claim.
  def detected_content_type
    Marcel::MimeType.for(@attachable.tempfile, name: @attachable.original_filename.to_s)
  end
end
