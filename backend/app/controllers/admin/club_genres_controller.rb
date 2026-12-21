module Admin
  class ClubGenresController < Admin::ApplicationController
    def index
      @report = ClubGenreReport.new
    end
  end
end
