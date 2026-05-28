defmodule EarFlipsWeb.Router do
  use EarFlipsWeb, :router

  import EarFlipsWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {EarFlipsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", EarFlipsWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # Other scopes may use custom stacks.
  # scope "/api", EarFlipsWeb do
  #   pipe_through :api
  # end

  scope "/ws", EarFlipsWeb do
    get "/elevenlabs/speech-engine", ElevenLabsSpeechEngineController, :connect
  end

  scope "/internal", EarFlipsWeb do
    pipe_through :api

    post "/elevenlabs/speech-engine/init", ElevenLabsSpeechEngineApiController, :init
    post "/elevenlabs/speech-engine/turn", ElevenLabsSpeechEngineApiController, :turn
    post "/elevenlabs/speech-engine/close", ElevenLabsSpeechEngineApiController, :close
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:ear_flips, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: EarFlipsWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", EarFlipsWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{EarFlipsWeb.UserAuth, :require_authenticated}] do
      live "/people", AdminLive.PeopleIndex, :index
      live "/people/new", AdminLive.PersonForm, :new
      live "/people/:id", AdminLive.PersonShow, :show
      live "/people/:id/edit", AdminLive.PersonForm, :edit
      live "/people/:slug/train", AdminLive.PersonTraining, :show
      live "/people/:slug/train/:collection_slug", AdminLive.PersonTraining, :show
      live "/training-content", AdminLive.TrainingContent, :index
      live "/training-content/:collection_slug", AdminLive.TrainingContent, :show
      live "/memory", AdminLive.MemoryIndex, :index
      live "/voice-sessions", AdminLive.VoiceSessionIndex, :index
      live "/voice-sessions/test", AdminLive.VoiceSessionTest, :index
      live "/voice-sessions/:id", AdminLive.VoiceSessionShow, :show

      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    post "/elevenlabs/speech-engine/token", ElevenLabsSpeechEngineApiController, :create_token

    post "/elevenlabs/speech-engine/bind",
         ElevenLabsSpeechEngineApiController,
         :bind_browser_session

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", EarFlipsWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{EarFlipsWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
