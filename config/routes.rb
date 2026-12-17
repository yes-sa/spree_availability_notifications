Spree::Core::Engine.add_routes do
  namespace :api, defaults: { format: 'json' } do
    namespace :v3, except: %i[new edit] do
      namespace :store do
        resources :availability_notifications, only: [:create]
      end

      namespace :admin do
        resources :availability_notifications, only: %i[index show] do
          get :export, on: :collection
        end
      end
    end
  end
end
