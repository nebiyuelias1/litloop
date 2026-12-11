Rails.application.routes.draw do
  namespace :admin do
    resources :books
    resources :book_duplicate_candidates, only: [ :index, :show ] do
      collection { post :scan }
      member do
        post :merge
        post :dismiss
      end
    end
    resources :book_clubs
    resources :book_club_members
    resources :book_reads
    resources :polls
    resources :book_swaps
    resources :poll_options
    resources :poll_votes
    resources :book_tags
    resources :discussion_questions
    resources :ratings
    resources :reviews
    resources :review_likes
    resources :tags
    resources :users

    root to: "books#index"
  end
  devise_for :users, controllers: {
    registrations: "users/registrations",
    sessions: "users/sessions",
    passwords: "users/passwords",
    confirmations: "users/confirmations"
  }
  # Settings (/users/edit): name and photo save without the current password.
  devise_scope :user do
    patch "users/profile", to: "users/registrations#update_profile", as: :user_profile
    delete "users/profile/photo", to: "users/registrations#remove_photo", as: :user_profile_photo
    post "users/password/setup", to: "users/registrations#send_password_setup", as: :user_password_setup
  end
  # Settings → Linked devices (KOReader reading sync)
  resources :api_tokens, path: "users/devices", only: [ :destroy ]
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", :as => :rails_health_check

  # Social logins
  get "/telegram_mini_app/login", to: "telegram_mini_app_login#create", as: :telegram_mini_app_login
  post "/telegram_login/oidc", to: "telegram_login#oidc", as: :telegram_login_oidc
  # The native apps sign in via GET (the id_token arrives through the OS-verified
  # Telegram app channel); the web popup flow uses POST with the session nonce.
  get "/telegram_login/oidc", to: "telegram_login#oidc"
  # Google Sign-In: the web button POSTs with the session nonce; the native
  # apps GET with the id_token from the platform SDK.
  post "/google_login/oidc", to: "google_login#oidc", as: :google_login_oidc
  get "/google_login/oidc", to: "google_login#oidc"
  get "/line_login/authorize", to: "line_login#authorize", as: :line_login_authorize
  get "/line_login/callback", to: "line_login#callback", as: :line_login_callback
  get "/line_login/native", to: "line_login#native", as: :line_login_native
  get "upcoming_book_reads", to: "home#upcoming", as: :upcoming_book_reads

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  root "home#index"

  # First-run tour for the apps
  get "onboarding", to: "onboarding#show", as: :onboarding

  get "/books/search", to: "books#search", as: :books_search

  # Book resources (public)
  resources :books do
    resources :ratings, only: [ :create ]
    resources :reviews, only: [ :create ] do
      resource :like, only: [ :create ], controller: "review_likes"
    end
    member do
      get :cover
    end
  end

  resources :book_clubs do
    collection do
      get :discover
    end

    resource :membership, controller: "book_club_members", only: [ :create, :destroy ]
    resources :members, controller: "book_club_members", only: [ :update, :destroy ]
    resources :membership_requests, only: [ :create ] do
      member do
        patch :approve
        patch :reject
        delete :cancel
      end
    end
    resources :book_reads do
      resource :rsvp, controller: "book_read_rsvps", only: [ :create, :update ]
      resources :discussion_questions, only: [ :create, :update, :destroy ]
      resources :poll_votes, only: [ :create ]

      member do
        get :finalize
        patch :select_book
      end
    end
  end

  get "library", to: "books#index", as: :library

  # Simple API namespace for small JSON endpoints
  namespace :api do
    namespace :v1 do
      # GET /api/v1/auth/check - returns JSON about current authentication state
      get "auth/check", to: "auth#check"

      # KOReader reading sync. Linking an e-reader (RFC 8628 device flow):
      namespace :device do
        resources :pairings, only: [ :create ]
        post "token", to: "tokens#create"
      end

      # ...then syncing it, with the token as a Bearer header.
      namespace :reading do
        resources :events, only: [ :create ]
        put "books/:book_id/highlights", to: "highlights#update", as: :book_highlights,
          constraints: { book_id: /[^\/]+/ }, format: false
        get "stats", to: "stats#show"
      end
    end
  end

  # Secure dashboard to only admin users
  authenticate :user, ->(u) { u.admin? } do
    mount MissionControl::Jobs::Engine, at: "/jobs"
    mount Stoplight::Admin, at: "/stoplights"
  end

  authenticate :user do
    resources :users, only: [ :index, :show ] do
      member do
        get :reads
        get :reviews
      end
    end
    get "profile", to: "users#show", as: :profile
  end

  # Reading stats from a linked e-reader (KOReader).
  get "reading", to: "reading_stats#show", as: :reading_stats

  # Approving an e-reader's link code (see DevicePairing), on any phone.
  get "link", to: "device_links#new", as: :link_device
  post "link", to: "device_links#create"
  get "link/confirm", to: "device_links#confirm", as: :confirm_link_device
  post "link/approve", to: "device_links#approve", as: :approve_link_device
  post "link/deny", to: "device_links#deny", as: :deny_link_device
  get "link/done", to: "device_links#done", as: :linked_device

  resources :configurations, only: [] do
    get :ios_v1, on: :collection
    get :android_v1, on: :collection
  end

  # Apps: after a sign-in or sign-out, rebuild the tabs, then open `to`.
  get "session_changed", to: "session_changed#show", as: :session_changed

  get "privacy", to: "pages#privacy", as: :privacy
  get "terms", to: "pages#terms", as: :terms

  # Deep linking & app association endpoints
  get ".well-known/apple-app-site-association", to: "well_known#apple_app_site_association"
  get "apple-app-site-association", to: "well_known#apple_app_site_association"
  get ".well-known/assetlinks.json", to: "well_known#assetlinks", format: false
end
