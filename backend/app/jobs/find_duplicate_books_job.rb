class FindDuplicateBooksJob < ApplicationJob
  queue_as :default

  def perform
    result = Books::DuplicateScanner.new.call
    Rails.logger.info("[FindDuplicateBooksJob] #{result.to_h}")
  end
end
