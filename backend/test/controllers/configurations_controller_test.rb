require "test_helper"

class ConfigurationsControllerTest < ActionDispatch::IntegrationTest
  %w[ios_v1 android_v1].each do |app|
    test "#{app}: pulling down doesn't reload the Wrapped, but still does elsewhere" do
      wrapped = book_club_wrapped_path(book_clubs(:one), 2026)
      assert_equal false, properties(app, wrapped)["pull_to_refresh_enabled"]
      assert_equal false, properties(app, "#{wrapped}?locale=am")["pull_to_refresh_enabled"]
      assert_not_equal false, properties(app, book_club_path(book_clubs(:one)))["pull_to_refresh_enabled"]
    end

    test "#{app}: closing the Wrapped goes back to the club page underneath" do
      club = book_clubs(:one)
      assert_equal "replace", properties(app, book_club_path(club, tab: "insights"))["query_string_presentation"]
      assert_equal "replace", properties(app, book_club_path(club, locale: "am", tab: "insights"))["query_string_presentation"]
      assert_nil properties(app, book_club_path(club))["query_string_presentation"]
    end
  end

  private

  # Merges every matching rule in order, like the apps do.
  def properties(app, path)
    get "/configurations/#{app}.json"
    response.parsed_body["rules"]
      .select { |rule| rule["patterns"].any? { |pattern| path.match?(Regexp.new(pattern)) } }
      .reduce({}) { |merged, rule| merged.merge(rule["properties"]) }
  end
end
