class ConfigurationsController < ApplicationController
  # The apps match these patterns against the path plus any query string.
  SHARED_RULES = [
    # The Wrapped is a full-screen story with its own gestures, where pulling
    # down would reload it and start over.
    {
      patterns: [ "/book_clubs/[^/]+/wrapped/" ],
      properties: { pull_to_refresh_enabled: false }
    },
    # Closing the Wrapped visits the club's Insights tab. Ignoring the query
    # string makes the apps go back to the club page underneath, instead of
    # opening a second one on top.
    {
      patterns: [ "/book_clubs/[^/]+\\?(.*&)?tab=insights" ],
      properties: { query_string_presentation: "replace" }
    }
  ].freeze

  def ios_v1
    render json: {
      settings: {},
      rules: [
        {
          patterns: [
            "/new$",
            "/edit$"
          ],
          properties: {
            context: "modal"
          }
        },
        *SHARED_RULES
      ]
    }
  end

  def android_v1
    render json: {
      settings: {},
      rules: [
        {
          patterns: [
            ".*"
          ],
          properties: {
            uri: "hotwire://fragment/web",
            pull_to_refresh_enabled: true
          }
        },
        {
          patterns: [
            "/new$",
            "/edit$"
          ],
          properties: {
            context: "modal",
            pull_to_refresh_enabled: false
          }
        },
        *SHARED_RULES
      ]
    }
  end
end
