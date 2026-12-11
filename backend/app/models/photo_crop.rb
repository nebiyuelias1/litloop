# The square of a profile photo shown as the avatar, framed in the Settings
# crop editor (photo_crop_controller.js).
#
# It is kept as fractions of the photo's width and height, so it holds for
# any size of the photo: the editor frames a downsized copy, the avatar is
# cut from the original. Both read the photo upright (EXIF orientation
# applied), as browsers show it and libvips loads it.
module PhotoCrop
  KEYS = %w[x y width height].freeze

  # Fractions with more digits than this are noise: a millionth of a 10,000
  # pixel photo is a hundredth of a pixel.
  PRECISION = 6

  module_function

  # A frame from a form or JSON as { "x", "y", "width", "height" }, sized to
  # fit inside the photo, or nil when it isn't four positive sizes and
  # non-negative offsets.
  def normalize(value)
    return if value.blank? || !value.respond_to?(:to_h)

    raw = value.to_h.transform_keys(&:to_s)
    numbers = KEYS.map { |key| Float(raw[key], exception: false) }
    return unless numbers.all? { |n| n&.finite? }

    x, y, width, height = numbers
    return unless width.positive? && height.positive? && x >= 0 && y >= 0

    width = width.clamp(0, 1)
    height = height.clamp(0, 1)
    KEYS.zip([ x.clamp(0, 1 - width), y.clamp(0, 1 - height), width, height ])
        .to_h { |key, n| [ key, n.round(PRECISION) ] }
  end

  # The frame on a photo of this size as [left, top, side, side] pixels, the
  # arguments of libvips' crop; nil while the photo's size is unknown. The
  # side is the frame's shorter edge, so the cut is always square.
  def pixels(crop, photo_width, photo_height)
    photo_width = photo_width.to_i
    photo_height = photo_height.to_i
    return unless crop.present? && photo_width.positive? && photo_height.positive?

    side = [ crop["width"] * photo_width, crop["height"] * photo_height ].min.round
    side = side.clamp(1, [ photo_width, photo_height ].min)
    left = (crop["x"] * photo_width).round.clamp(0, photo_width - side)
    top = (crop["y"] * photo_height).round.clamp(0, photo_height - side)
    [ left, top, side, side ]
  end
end
