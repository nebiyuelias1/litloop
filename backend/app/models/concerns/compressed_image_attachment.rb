# Compresses photo uploads as they're assigned, before Active Storage builds
# their blob, so only the smaller copy is ever stored. Covers both
# `record.photo = upload` (forms) and `record.photo.attach(upload)`, which
# goes through the same writer.
#
#   compresses_image_attachment :photo, max_dimension: 512, max_input_size: 5.megabytes
#
# An upload that claims to be an image but can't be decoded isn't attached;
# check unreadable_image?(:photo) in the model's validations to report it.
module CompressedImageAttachment
  extend ActiveSupport::Concern

  included do
    # Attachment name => max_dimension, for StoredImageCompressor.
    class_attribute :compressed_image_attachments, instance_accessor: false, default: {}
  end

  class_methods do
    def compresses_image_attachment(name, max_dimension:, max_input_size:)
      self.compressed_image_attachments = compressed_image_attachments.merge(name.to_s => max_dimension)

      define_method(:"#{name}=") do |attachable|
        compressed = ImageCompressor.call(attachable, max_dimension:, max_input_size:)
        unreadable_images.delete(name)

        if compressed.equal?(ImageCompressor::UNREADABLE)
          unreadable_images << name
          attachment_changes.delete(name.to_s)
        else
          super(compressed)
        end
      end
    end
  end

  def unreadable_image?(name)
    unreadable_images.include?(name)
  end

  private

  def unreadable_images
    @unreadable_images ||= Set.new
  end
end
