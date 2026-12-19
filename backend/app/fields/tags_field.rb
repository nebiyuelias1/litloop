require "administrate/field/has_many"

# Administrate's has-many picker with the tags in alphabetical order; its own
# lists them as they were created.
class TagsField < Administrate::Field::HasMany
  private

  def candidate_resources
    super.order(:name)
  end
end
