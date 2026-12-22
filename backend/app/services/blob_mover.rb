# Moves Active Storage blobs from one configured service to another (see
# config/storage.yml), e.g. from the server's disk to Cloudflare R2. Each file
# is checked against the blob's checksum on the way out and again by the
# target on upload, and only then does the blob point at the new service.
# Source files are left in place. Safe to re-run: it picks up only blobs still
# on the source, and a file already on the target isn't uploaded twice.
#
# A blob whose file is gone from the source is skipped and stays where it is:
# there's nothing to copy, and it shouldn't stop the others.
class BlobMover
  Result = Struct.new(:moved, :already_there, :missing, keyword_init: true)

  def initialize(from:, to:)
    @from = from.to_s
    @to = to.to_s
    @source = ActiveStorage::Blob.services.fetch(@from)
    @target = ActiveStorage::Blob.services.fetch(@to)
  end

  # Yields each blob with what happened to it: :moved, :already_there or
  # :missing. Raises on a file that doesn't match its checksum, and that blob
  # stays on the source.
  def call
    result = Result.new(moved: 0, already_there: 0, missing: 0)

    ActiveStorage::Blob.where(service_name: @from).find_each do |blob|
      outcome = move(blob)
      result[outcome] += 1
      yield blob, outcome if block_given?
    end

    result
  end

  private
    def move(blob)
      if @target.exist?(blob.key)
        outcome = :already_there
      else
        copy(blob)
        outcome = :moved
      end
      blob.update_columns(service_name: @to)
      outcome
    rescue ActiveStorage::FileNotFoundError
      :missing
    end

    def copy(blob)
      @source.open(blob.key, checksum: blob.checksum, verify: blob.checksum.present?) do |file|
        @target.upload(blob.key, file, checksum: blob.checksum, content_type: blob.content_type,
          filename: blob.filename, disposition: :inline)
      end
    end
end
