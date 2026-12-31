defmodule SubscoreWeb.Router do
  use SubscoreWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Guardian-based pipeline — kept for reference during transition
  pipeline :authenticated do
    plug Subscore.Auth.Pipeline
    plug SubscoreWeb.Plugs.OrgScope
  end

  # Supabase JWT pipeline — replaces :authenticated for protected routes
  pipeline :supabase_auth do
    plug SubscoreWeb.Plugs.SupabaseAuth
  end

  # Public routes (no auth required)
  scope "/api/auth", SubscoreWeb do
    pipe_through :api

    post "/signup", AuthController, :signup
    post "/login", AuthController, :login
  end

  # Protected routes (Supabase JWT required)
  scope "/api", SubscoreWeb do
    pipe_through [:api, :supabase_auth]

    get "/auth/me", AuthController, :me

    # Workspace (agent-native entry point)
    get "/workspace", WorkspaceController, :show

    # Contract generation (before :id routes to avoid conflicts)
    get "/contracts/templates", GenerationController, :templates
    post "/contracts/generate", GenerationController, :generate

    # Contracts
    get "/contracts", ContractController, :index
    get "/contracts/:id", ContractController, :show
    delete "/contracts/:id", ContractController, :delete

    # File upload
    post "/contracts/upload", UploadController, :upload

    # Analysis
    post "/contracts/:contract_id/analyze", AnalysisController, :create
    get "/contracts/:contract_id/analyses", AnalysisController, :index
    get "/analyses/:id", AnalysisController, :show
    get "/analyses/:analysis_id/clauses", AnalysisController, :clauses

    # Estimating
    resources "/estimates", EstimateController, except: [:new, :edit] do
      post "/line_items", EstimateController, :add_line_item
      put "/line_items/:line_item_id", EstimateController, :update_line_item
      delete "/line_items/:line_item_id", EstimateController, :delete_line_item
      post "/sections", EstimateController, :create_section
      delete "/sections/:section_id", EstimateController, :delete_section
      post "/recalculate", EstimateController, :recalculate
      post "/bid", EstimateController, :generate_bid
    end

    get "/unit_costs", EstimateController, :list_unit_costs

    # Projects
    resources "/projects", ProjectController, except: [:new, :edit] do
      post "/members", ProjectController, :add_member
      get "/daily_logs", ProjectController, :daily_logs
      post "/daily_logs", ProjectController, :create_daily_log
      get "/change_orders", ProjectController, :change_orders
      post "/change_orders", ProjectController, :create_change_order
      get "/rfis", ProjectController, :rfis
      post "/rfis", ProjectController, :create_rfi
    end

    # Learning (behavioral signals)
    post "/learning/events", LearningController, :record

    # Conversation
    post "/conversation/chat", ConversationController, :chat

    # Desk
    get "/desk", DeskController, :index
    post "/desk/:id/dismiss", DeskController, :dismiss

    # Users
    get "/users", UserController, :index

    # Finance
    get "/finance/overview", FinanceController, :overview

    # Integrations
    get "/integrations/providers", IntegrationController, :providers
    get "/integrations", IntegrationController, :index
    post "/integrations/:provider/connect", IntegrationController, :connect
    delete "/integrations/:connection_id", IntegrationController, :disconnect
    get "/integrations/:connection_id/status", IntegrationController, :status
    post "/integrations/:connection_id/sync", IntegrationController, :trigger_sync
    get "/integrations/:connection_id/signals", IntegrationController, :signals

    # Substrate
    scope "/substrate" do
      get "/events", SubstrateController, :events
      get "/projects/:project_id/drawings", SubstrateController, :drawing_sheets
      post "/projects/:project_id/drawings", SubstrateController, :upload_drawing
      get "/projects/:project_id/drawings/conflicts", SubstrateController, :conflicts
      post "/projects/:project_id/drawings/index", SubstrateController, :index_drawings

      # Document management
      post "/documents/upload", SubstrateController, :upload_document
      get "/documents", SubstrateController, :list_documents
      get "/documents/:id", SubstrateController, :show_document
    end
  end

  # OAuth callbacks (public — browser redirects from providers, no JWT)
  scope "/auth/integrations", SubscoreWeb do
    pipe_through [:api]
    get "/:provider/callback", IntegrationController, :callback
  end

  # Integration webhooks (public — signature verified per provider)
  scope "/api/webhooks", SubscoreWeb do
    pipe_through :api
    post "/:provider/:connection_id", WebhookController, :handle
  end

  # Health check
  scope "/api", SubscoreWeb do
    pipe_through :api
    get "/health", HealthController, :check
  end
end
