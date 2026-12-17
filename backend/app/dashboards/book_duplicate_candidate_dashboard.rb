require "administrate/base_dashboard"

# Gives the duplicate review queue its "Duplicate books" navigation
# link. The pages themselves are custom (Admin::BookDuplicateCandidatesController).
class BookDuplicateCandidateDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    book: Field::BelongsTo,
    duplicate: Field::BelongsTo.with_options(class_name: "Book"),
    score: Field::Number.with_options(decimals: 2),
    status: Field::String
  }.freeze

  COLLECTION_ATTRIBUTES = %i[book duplicate score status].freeze
  SHOW_PAGE_ATTRIBUTES = COLLECTION_ATTRIBUTES
  FORM_ATTRIBUTES = [].freeze
  COLLECTION_FILTERS = {}.freeze
end
