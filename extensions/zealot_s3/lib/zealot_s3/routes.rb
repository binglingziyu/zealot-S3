# frozen_string_literal: true

module ZealotS3
  module Routes
    def storage_and_access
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
    end

    def install_links
      get 'install_links/:public_slug/qrcode', to: 'public_links#qrcode', as: :public_install_qrcode, format: false, defaults: { format: :png }
      post 'install_links/:public_slug/auth', to: 'public_links#auth', as: :public_install_auth, format: false
      get 'install_links/:public_slug/channels/:channel_id', to: 'public_links#release', as: :public_install_channel, format: false
      get 'install_links/:public_slug/releases/:release_id/download', to: 'public_links#download', as: :public_install_download, format: false
      get 'install_links/:public_slug/releases/:release_id/install', to: 'public_links#install', as: :public_install_manifest, format: false
      get ':public_slug', to: 'public_links#show', as: :public_install, format: false,
        constraints: ->(request) { PublicLink.dispatch?(request.path_parameters[:public_slug]) }
    end
  end
end
