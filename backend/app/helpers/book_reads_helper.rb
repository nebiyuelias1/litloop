module BookReadsHelper
  # Fields on the schedule wizard's last step; any other error belongs to the
  # details step (the book, the poll or the swap).
  SCHEDULE_WIZARD_MEETUP_ERRORS = %i[meetup_time meetup_location meetup_place_id meetup_address max_capacity].freeze

  # The step a new-read form opens on: the first, or after a failed save the
  # step holding the first error, so the host lands on what needs fixing.
  def schedule_wizard_start_step(book_read)
    errors = book_read.errors.attribute_names
    return "type" if errors.empty?

    (errors - SCHEDULE_WIZARD_MEETUP_ERRORS).any? ? "details" : "meetup"
  end
end
