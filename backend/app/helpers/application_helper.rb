module ApplicationHelper
  def app_name
    Rails.configuration.x.app_name
  end

  LINK_HTML = { target: "_blank", rel: "noopener noreferrer", class: "text-primary hover:text-accent underline decoration-accent/40 underline-offset-2" }.freeze

  def formatted_text(text)
    return "" if text.blank?
    auto_link(simple_format(text), html: LINK_HTML)
  end

  def flash_classes(type)
    case type.to_sym
    when :notice, :success
      "bg-green-50 border-green-200 text-green-800"
    when :alert, :error
      "bg-red-50 border-red-200 text-red-800"
    when :warning
      "bg-yellow-50 border-yellow-200 text-yellow-800"
    else
      "bg-blue-50 border-blue-200 text-blue-800"
    end
  end

  # key: the apps' name for the tab (see Tabs.swift / Tabs.kt), so they can label
  #   their own tab bars with the same translated names this menu shows.
  # icon: references a shared icon partial (generated from root icons/ by `bundle exec rake theme:generate`)
  def main_navigation_items
    [
      {
        key: "home",
        name: t("home_menu"),
        path: root_path,
        match_controllers: [ "home" ], # Match if we're in the home controller
        icon: "home"
      },
      {
        key: "library",
        name: t("library_menu"),
        path: library_path,
        match_controllers: [ "books" ],
        icon: "library"
      },
      {
        key: "clubs",
        name: t("club_menu"),
        path: book_clubs_path,
        match_controllers: [ "book_clubs" ],
        icon: "clubs"
      },
      {
        key: "profile",
        name: t("profile_menu"),
        path: user_signed_in? ? profile_path : new_user_session_path,
        match_controllers: [ "users", "devise/sessions", "devise/registrations", "devise/passwords" ],
        icon: "profile"
      }
    ]
  end

  # The tab names in the current language, keyed as the apps' tabs are. The apps
  # have no translations of their own: the tab-bar bridge message carries these.
  def native_tab_titles
    main_navigation_items.to_h { |item| [ item[:key], item[:name] ] }
  end

  # Tells the apps whether to show their tab bar (see bridge/tab_bar_controller.js)
  # and what to call its tabs. `event` is "show", "hide" or "hide-when-pushed".
  # Leave it out for the controller's default, "hide".
  def native_tab_bar_tag(event = nil)
    tag.div(
      hidden: true,
      data: {
        controller: "bridge--tab-bar",
        "bridge--tab-bar-event-value": event,
        "bridge--tab-bar-titles-value": native_tab_titles.to_json
      }
    )
  end

  def is_active_nav_item?(item)
    return false unless item[:match_controllers]

    # Check if the current controller name matches any in the item's list
    # e.g., if we are at /books/123, the controller is 'books'
    item[:match_controllers].include?(controller_name)
  end

  def show_bottom_nav?
    controller_name == "home" && action_name == "index"
  end

  # Path to the current page in `locale`. On non-GET re-renders (e.g. a 422
  # validation error from POST /users or PUT /users/password), link to the
  # matching GET form action instead of a POST/PUT-only route.
  # choose_locale: the choice is saved on the account (ApplicationController#remember_chosen_locale).
  def locale_switch_path(locale)
    if request.get? || request.head?
      query = request.query_parameters.merge("locale" => locale.to_s, "choose_locale" => "1").to_query
      return "#{request.path}?#{query}"
    end

    fallback_action = case action_name
    when "create", "new" then :new
    when "update", "edit" then :edit
    end

    if fallback_action
      options = { action: fallback_action, locale: locale, choose_locale: 1, only_path: true }
      if fallback_action == :edit && (token = params.dig(:user, :reset_password_token).presence)
        options[:reset_password_token] = token
      end
      url_for(options)
    else
      root_path(locale: locale, choose_locale: 1)
    end
  rescue ActionController::UrlGenerationError
    root_path(locale: locale, choose_locale: 1)
  end
end
