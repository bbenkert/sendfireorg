defmodule SendfireWeb.Router do
  use SendfireWeb, :router

  import SendfireWeb.UserAuth

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {SendfireWeb.Layouts, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
    plug(:fetch_current_scope_for_user)
  end

  pipeline :api do
    plug(:accepts, ["json"])
  end

  ## Guest-only authentication routes (Laravel routes/auth.php)

  scope "/", SendfireWeb do
    pipe_through([:browser, :redirect_if_user_is_authenticated])

    get("/register", UserRegistrationController, :new)
    post("/register", UserRegistrationController, :create)

    get("/login", UserSessionController, :new)
    post("/login", UserSessionController, :create)

    get("/forgot-password", PasswordResetController, :new)
    post("/forgot-password", PasswordResetController, :create)
    get("/reset-password/:token", PasswordResetController, :edit)
    post("/reset-password", PasswordResetController, :update)
  end

  ## Authenticated auth routes

  scope "/", SendfireWeb do
    pipe_through([:browser, :require_authenticated_user])

    get("/verify-email", EmailVerificationController, :notice)
    get("/verify-email/status", EmailVerificationController, :status)
    post("/email/verification-notification", EmailVerificationController, :send_notification)

    get("/confirm-password", UserSessionController, :confirm_password_form)
    post("/confirm-password", UserSessionController, :confirm_password)

    put("/password", ProfileController, :update_password)
    post("/logout", UserSessionController, :delete)
  end

  ## Email verification link (works with or without session, like Laravel's signed URL)

  scope "/", SendfireWeb do
    pipe_through([:browser])

    get("/verify-email/:token", EmailVerificationController, :verify)
  end

  ## Public pages

  scope "/", SendfireWeb do
    pipe_through(:browser)

    get("/", PageController, :home)
    get("/about", PageController, :about)
    get("/terms-of-service", PageController, :terms)
    get("/privacy-policy", PageController, :privacy)

    get("/missionaries", MissionaryController, :index)
    get("/missionaries/:id", MissionaryController, :show)

    get("/prayer-requests", PrayerRequestController, :index)
  end

  ## Authenticated app routes

  scope "/", SendfireWeb do
    pipe_through([:browser, :require_authenticated_user, :require_verified_email])

    get("/dashboard", DashboardController, :index)
    get("/dashboard/supporter", DashboardController, :supporter)
    get("/dashboard/missionary", DashboardController, :missionary)
    get("/dashboard/organization-admin", DashboardController, :organization_admin)
  end

  scope "/", SendfireWeb do
    pipe_through([:browser, :require_authenticated_user])

    get("/profile", ProfileController, :edit)
    get("/profile/security", ProfileController, :security)
    patch("/profile", ProfileController, :update)
    put("/profile", ProfileController, :update)
    delete("/profile", ProfileController, :delete)

    get("/missionary/onboarding", MissionaryOnboardingController, :show)

    # Prayer request management (new before public :id route)
    get("/prayer-requests/new", PrayerRequestController, :new)
    post("/prayer-requests", PrayerRequestController, :create)
  end

  ## Public prayer request show (after /prayer-requests/new)

  scope "/", SendfireWeb do
    pipe_through(:browser)

    get("/prayer-requests/:id", PrayerRequestController, :show)
  end

  scope "/", SendfireWeb do
    pipe_through([:browser, :require_authenticated_user])

    get("/prayer-requests/:id/edit", PrayerRequestController, :edit)
    patch("/prayer-requests/:id", PrayerRequestController, :update)
    put("/prayer-requests/:id", PrayerRequestController, :update)
    delete("/prayer-requests/:id", PrayerRequestController, :delete)

    post("/prayer-requests/:id/pray", PrayerRequestController, :pray)
    delete("/prayer-requests/:id/pray", PrayerRequestController, :unpray)
    post("/prayer-requests/:id/mark-answered", PrayerRequestController, :mark_answered)
    post("/prayer-requests/:id/reopen", PrayerRequestController, :reopen)
    get("/prayer-requests/:id/prayer-warriors", PrayerRequestController, :prayer_warriors)

    # Following
    post("/follow/:type/:id", FollowController, :create)
    delete("/follow/:type/:id", FollowController, :delete)
    get("/user/following", FollowController, :following)
    get("/:type/:id/followers", FollowController, :followers)

    # Missionary updates
    get("/missionary-updates/new", MissionaryUpdateController, :new)
    post("/missionary-updates", MissionaryUpdateController, :create)
    get("/missionary-updates/:id/edit", MissionaryUpdateController, :edit)
    patch("/missionary-updates/:id", MissionaryUpdateController, :update)
    put("/missionary-updates/:id", MissionaryUpdateController, :update)
    delete("/missionary-updates/:id", MissionaryUpdateController, :delete)

    # Missionary profile settings
    get("/missionary-profile/settings", MissionaryProfileSettingsController, :edit)
    put("/missionary-profile/settings", MissionaryProfileSettingsController, :update)
    get("/missionary-profile/preview", MissionaryProfileSettingsController, :preview)

    # Messaging
    get("/messages", MessageController, :index)
    get("/messages/new", MessageController, :new)
    post("/messages", MessageController, :create)
    post("/messages/mark-all-read", MessageController, :mark_all_read)
    get("/messages/:id", MessageController, :show)
    get("/messages/:id/edit", MessageController, :edit)
    patch("/messages/:id", MessageController, :update)
    put("/messages/:id", MessageController, :update)
    delete("/messages/:id", MessageController, :delete)
    post("/messages/:id/toggle-read", MessageController, :toggle_read)
    post("/messages/:id/toggle-star", MessageController, :toggle_star)
    post("/messages/:id/toggle-archive", MessageController, :toggle_archive)
    post("/messages/:id/reply", MessageController, :reply)
  end

  ## Admin routes

  scope "/admin", SendfireWeb.Admin, as: :admin do
    pipe_through([:browser, :require_authenticated_user, :require_verified_email, :require_admin])

    get("/dashboard", DashboardController, :index)

    get("/users", UserController, :index)
    get("/users/:id", UserController, :show)
    patch("/users/:id", UserController, :update)
    put("/users/:id", UserController, :update)

    get("/missionaries", MissionaryController, :index)
    get("/missionaries/:id", MissionaryController, :show)
    delete("/missionaries/:id", MissionaryController, :delete)

    get("/prayer-requests", PrayerRequestController, :index)
    get("/prayer-requests/:id", PrayerRequestController, :show)
    delete("/prayer-requests/:id", PrayerRequestController, :delete)

    get("/messages", MessageController, :index)
    get("/messages/:id", MessageController, :show)
    delete("/messages/:id", MessageController, :delete)

    post("/organizations/:id/approve", OrganizationController, :approve)
    post("/organizations/:id/reject", OrganizationController, :reject)
    post("/organizations/:id/manager", OrganizationController, :update_manager)

    post(
      "/organizations/:id/missionaries/:profile_id/verify",
      OrganizationController,
      :verify_missionary
    )

    get("/organizations", OrganizationController, :index)
    get("/organizations/new", OrganizationController, :new)
    post("/organizations", OrganizationController, :create)
    get("/organizations/:id", OrganizationController, :show)
    get("/organizations/:id/edit", OrganizationController, :edit)
    patch("/organizations/:id", OrganizationController, :update)
    put("/organizations/:id", OrganizationController, :update)
    delete("/organizations/:id", OrganizationController, :delete)
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:sendfire, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through(:browser)

      live_dashboard("/dashboard", metrics: SendfireWeb.Telemetry)
      forward("/mailbox", Plug.Swoosh.MailboxPreview)
    end
  end
end
