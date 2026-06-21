Rails.application.routes.draw do
  root "dashboard#index"
  resources :inventory_items, only: [ :index, :edit, :update ]
  resources :reservations, only: [ :index, :new, :create, :show ] do
    member do
      post :commit
      post :cancel
    end
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
