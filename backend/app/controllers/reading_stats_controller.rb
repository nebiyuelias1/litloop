# /reading: the signed-in member's e-reader stats (see ReadingStats), in
# their browser's time zone (ApplicationController#set_time_zone).
class ReadingStatsController < ApplicationController
  before_action :authenticate_user!

  def show
    @stats = ReadingStats.new(current_user)
    @linked = current_user.api_tokens.active.exists?
  end
end
