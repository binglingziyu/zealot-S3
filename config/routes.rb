# frozen_string_literal: true

Rails.application.routes.draw do
  get 'package_stream/:stored_id', to: 'package_streams#show', as: :package_stream
  resources :upload_sessions, only: %i[create show destroy] do
    member do
      get :parts
      post :parts
      post :complete
      post :retry_parse
    end
  end
  namespace :api do
    resources :storage_profiles, except: %i[new edit] do
      post :check, on: :member
    end
    resources :groups, except: %i[new edit] do
      member do
        get :members
        post :add_member
        delete 'members/:membership_id', action: :remove_member
        get :available_storage
      end
    end
    resources :upload_sessions, only: %i[create show destroy] do
      member do
        get :parts
        post :parts
        post :complete
        post :retry_parse
      end
    end
  end

  resources :groups do
    member do
      post :add_member
      delete 'members/:membership_id', action: :remove_member, as: :remove_member
    end
  end
  resources :storage_profiles, except: :show do
    member { post :check }
  end

  #############################################
  # User
  #############################################
  devise_for :users, controllers: {
    sessions: 'users/sessions',
    registrations: 'users/registrations',
    confirmations: 'users/confirmations',
    omniauth_callbacks: 'users/omniauth_callbacks',
  }, skip: %i[unlocks]

  devise_scope :user do
    get 'users/appearance', to: 'users/registrations#appearance', as: :user_appearance
    get 'users/security', to: 'users/registrations#security', as: :user_security
    get 'users/developer', to: 'users/registrations#developer', as: :user_developer
  end

  namespace :users do
    resources :personal_access_tokens, path: 'developer/tokens', only: %i[show edit update create destroy] do
      member do
        post :regenerate
        post :revoke
      end
    end
  end

  #############################################
  # Admin 
  #############################################
  authenticate :user, ->(user) { user.admin? } do
    namespace :admin do
      root to: 'overview#index'
      resources :settings
      resources :background_jobs, only: :index
      resources :system_info, only: :index
      resources :logs, only: %i[ index ] do
        collection do
          get :retrive
        end
      end

      mount GoodJob::Engine, at: 'jobs', as: :jobs
    end
  end

  #############################################
  # Misc
  #############################################
  resources :modals, only: :show, param: :type, constraints: { type: /[a-z0-9\-_]+/ }

  #############################################
  # API v1
  #############################################
  health_check_routes

  namespace :api do
    resources :users, except: %i[new edit] do
      collection do
        get :me
        get :search
        resources :tokens, controller: 'users/me_tokens', path: 'me/tokens', except: %i[new edit] do
          member do
            post :regenerate
            post :revoke
          end
        end
      end

      member do
        post :lock
        delete :unlock
      end

      resources :tokens, controller: 'users/tokens', only: %i[index destroy] do
        member do
          post :revoke
        end
      end
    end

    resources :apps, except: %i[new edit] do
      get :available_storage, on: :member
      collection do
        post :upload, to: 'apps/upload#create'

        get :latest, to: 'apps/latest#show'
        get :version_exist, to: 'apps/version_exist#show'
        get :versions, to: 'apps/versions#index'
        get 'versions/(:release_version)', to: 'apps/versions#show'
      end

      resources :schemes, except: %i[new edit], shallow: true do
        resources :channels, except: %i[new edit]
      end

      resources :collaborators, param: :user_id, except: %i[index new edit]
    end
    resources :releases, only: %i[update destroy]

    resources :debug_files, except: %i[new edit create] do
      collection do
        post :upload, action: :create
        get :download, to: 'debug_files/download#show'

        get 'exists/version', to: 'debug_files/exists#version'
        get 'exists/binary', to: 'debug_files/exists#binary'
        get 'exists/uuid', to: 'debug_files/exists#uuid'
      end
    end

    resources :devices, only: %i[update]
    resources :version, only: :index

    if Setting.show_footer_openapi_endpoints
      mount Rswag::Api::Engine => '/swagger', as: :openapi
      mount Rswag::Ui::Engine => '/swagger', as: :openapi_ui
    end

    match '*unmatched_route', via: :all, to: 'base#raise_not_found', format: :json
  end

  #############################################
  # API v2
  #############################################
  post '/graphql', to: 'graphql#execute'

  #############################################
  # Development Only
  #############################################
  if Rails.env.development?
    mount LetterOpenerWeb::Engine, at: '/tools/inbox'
    mount GraphiQL::Rails::Engine, at: "/tools/graphiql", graphql_path: "/graphql"
  end

  #############################################
  # Organization & Tenant Scope
  #############################################
  resources :organizations, only: %i[new create]

  get 'install_links/:public_slug/qrcode', to: 'public_links#qrcode', as: :public_install_qrcode, format: false, defaults: { format: :png }
  post 'install_links/:public_slug/auth', to: 'public_links#auth', as: :public_install_auth, format: false
  get 'install_links/:public_slug/channels/:channel_id', to: 'public_links#release', as: :public_install_channel, format: false
  get 'install_links/:public_slug/releases/:release_id/download', to: 'public_links#download', as: :public_install_download, format: false
  get 'install_links/:public_slug/releases/:release_id/install', to: 'public_links#install', as: :public_install_manifest, format: false
  get ':public_slug', to: 'public_links#show', as: :public_install, format: false,
    constraints: ->(request) { PublicLink.dispatch?(request.path_parameters[:public_slug]) }

  # Shared with slug validation so a new organization cannot shadow a route.
  # Use the live list: engines register their own reserved route words with the
  # host seam instead of duplicating them here.
  reserved_org_slugs = Zealot::Slug.reserved_words.map { |word| Regexp.escape(word) }

  scope '(:org_slug)', constraints: { org_slug: /(?!(#{reserved_org_slugs.join('|')})$)[a-z0-9\-_]+/ } do
    #############################################
    # App
    #############################################
    # Legacy per-device debug file list (see the Debug File section below).
    # Must be declared before `resources :apps` so it wins over the nested show.
    get '/apps/:app_id/debug_files/:device',
      constraints: { device: /Android|iOS/ },
      to: redirect { |params, _request|
        anchor = params[:device] == 'iOS' ? 'dsym' : 'proguard'
        "/apps/#{params[:app_id]}/debug_files##{anchor}"
      }

    resources :apps do
      resource :package_migration, only: %i[show create destroy]
      member do
        get :new_owner
        put :update_owner
      end

      collection do
        # A real page, not a redirect: the sidebar highlights it as its own entry.
        get 'archived', to: 'apps#archived'

        resources :archives, only: %i[update destroy], path: 'archived', module: :apps, as: 'archived_apps'
      end

      resources :collaborators, except: %i[show]

      resources :web_hooks, only: %i[index new create edit update destroy], module: :apps do
        member do
          post 'test/:event', action: :test, as: :test
        end
      end

      resources :schemes do
        resources :channels, except: %i[index show]
      end

      resources :debug_files, except: %i[edit update] do
        member do
          post :reprocess
        end
      end

      # App scoped teardowns, the global /teardowns stays as the toolbox entry.
      resources :teardowns, except: %i[edit update], path_names: { new: 'upload' }
    end

    resources :channels, only: %i[index show] do
      member do
        delete :destroy_releases
      end

      resources :web_hooks, only: %i[new create destroy] do
        member do
          post :enable
          post :disable
          get :deliveries
          post 'deliveries/:delivery_id/retry', to: 'web_hooks#retry_delivery', as: :retry_delivery
          post 'test/:event', to: 'web_hooks#test', as: :test
        end
      end

      resources :releases, path_names: { new: 'upload' } do
        scope module: :releases do
          get :install, to: 'install#show'
        end

        scope module: :releases do
          get 'qrcode(/:size)(/:theme)', to: 'qrcode#show', as: :qrcode, defaults: {
            size: 'md',
            theme: 'light',
            format: 'png'
          }
        end

        member do
          post :auth
        end
      end

      scope module: :channels do
        resources :versions, only: %i[index show destroy], constraints: { id: /(.+)+/ }
        resources :branches, only: %i[index destroy], constraints: { id: /(.+)+/ }
        resources :release_types, only: %i[index destroy], constraints: { id: /(.+)+/ }
      end
    end

    #############################################
    # Debug File (legacy URLs)
    #############################################
    # Keep the cross-app S3 upload entry alongside per-app debug files.
    get '/debug_files', to: 'debug_files#overview', as: :debug_files
    get '/debug_files/new', to: 'debug_files#choose_app', as: :new_debug_file

    get '/debug_files/:id', to: 'debug_files#legacy_show', as: :legacy_debug_file

    #############################################
    # Teardown
    #############################################
    resources :teardowns, except: %i[edit update], path_names: { new: 'upload' }

    #############################################
    # Download
    #############################################
    namespace :download do
      resources :releases, only: :show do
        member do
          get ':filename', action: :download, filename: /.+/, as: 'filename'
        end
      end

      resources :debug_files, only: :show do
        member do
          get ':filename', action: :download, filename: /.+/, as: 'filename'
        end
      end
    end

    #############################################
    # UDID (iOS/iPadOS/arm chip macOS)
    #############################################
    resources :udid, as: :udid, param: :udid, only: %i[ index show edit update ] do
      collection do
        get 'qrcode(/:size)(/:theme)', action: :qrcode, as: :qrcode, defaults: {
          size: 'xl',
          theme: 'light',
          format: 'png'
        }
        get :install
        post :retrieve, action: :create
      end

      member do
        post :register
      end
    end

    #############################################
    # Admin
    #############################################
    authenticate :user, ->(user) { user.admin? } do
      namespace :admin do
        resources :users do
          member do
            put :lock
            delete :unlock
            put :resend_confirmation
          end
        end
        resources :web_hooks, except: %i[ show new create ]
        resources :apple_teams, only: %i[ edit update ]
        resources :apple_keys, except: %i[ edit update ] do
          member do
            put :sync_devices
            get :private_key
          end
        end
        
        resources :backups do
          collection do
            get :parse_schedule
          end

          member do
            post :enable
            post :disable
            post :perform
            delete :job, action: :cancel_job
            get :archive, action: :download_archive
            delete :archive, action: :destroy_archive
          end
        end

        resources :services, only: [] do
          collection do
            # zealot service
            post :restart
            get :status
            # smtp
            post :smtp_verify
          end
        end
      end
    end

    ############################################
    # URL Friendly (no org_slug scope)
    ############################################
    channel_slug_constraint = Object.new
    channel_slug_constraint.define_singleton_method(:matches?) do |request|
      slug = request.path_parameters[:channel].presence || request.params[:channel].presence
      slug.present? && ::Channel.exists?(slug: slug)
    rescue ActiveRecord::ActiveRecordError
      false
    end

    constraints(channel_slug_constraint) do
      scope path: ':channel', format: false, as: :friendly_channel do
        get '/overview', to: 'channels#show'
        get '', to: 'releases#index', as: 'releases'
        get 'versions', to: 'channels/versions#index', as: 'versions'
        get 'versions/:name', to: 'channels/versions#show', name: /(.+)+/, as: 'version'
        delete 'versions/:name', to: 'channels/versions#destroy', name: /(.+)+/
        get 'release_types/:name', to: 'channels/release_types#index', name: /(.+)+/, as: 'release_types'
        delete 'release_types/:name', to: 'channels/release_types#destroy', name: /(.+)+/
        get 'branches/:name', to: 'channels/branches#index', name: /(.+)+/, as: 'branches'
        delete 'branches/:name', to: 'channels/branches#destroy', name: /(.+)+/
        get ':id', to: 'releases#show', as: 'release'
      end
    end

    # Keep the organization root after the channel routes so a real channel slug
    # wins the single-segment URL; unknown labels still fall back to the
    # default organization dashboard.
    root to: 'dashboards#index', constraints: ->(request) {
      request.path_parameters[:org_slug].blank? || defined?(Zealot::Pro)
    }
  end # scope (:org_slug)

  match '/', via: %i[post put patch delete], to: 'application#raise_not_found', format: false
  match '*unmatched_route', via: :all, to: 'application#raise_not_found', format: false
end
