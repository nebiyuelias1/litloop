require "administrate/base_dashboard"

class AuthorDashboard < Administrate::BaseDashboard
  ATTRIBUTE_TYPES = {
    id: Field::Number,
    name: Field::String,
    gender: Field::Select.with_options(
      collection: -> { Author.genders.keys },
      searchable: false
    ),
    country_code: Field::Select.with_options(
      collection: -> { CountryCodes.select_options },
      include_blank: true,
      searchable: false
    ),
    books: Field::HasMany,
    created_at: Field::DateTime,
    updated_at: Field::DateTime
  }.freeze

  COLLECTION_ATTRIBUTES = %i[
    id
    name
    gender
    country_code
    books
  ].freeze

  SHOW_PAGE_ATTRIBUTES = %i[
    id
    name
    gender
    country_code
    books
    created_at
    updated_at
  ].freeze

  FORM_ATTRIBUTES = %i[
    name
    gender
    country_code
  ].freeze

  # Type e.g. "unknown_gender:" in the admin search box.
  COLLECTION_FILTERS = {
    unknown_gender: ->(resources) { resources.where(gender: :unknown) },
    no_country: ->(resources) { resources.where(country_code: nil) },
    read_by_clubs: ->(resources) { resources.where(id: BookAuthor.joins(book: :book_reads).select(:author_id)) }
  }.freeze

  def display_resource(author)
    author.name
  end
end
