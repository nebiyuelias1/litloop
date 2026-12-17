require "administrate/base_dashboard"

# Only names the Club genres page in the admin menu; the page is a report
# (ClubGenreReport), not a table of records.
class ClubGenreDashboard < Administrate::BaseDashboard
  # There's no ClubGenre model; the menu accepts the controller's name instead.
  def self.model = :club_genres

  def self.resource_name(_opts)
    "Club genres"
  end
end
