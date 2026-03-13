Rails.application.routes.draw do
  root "pdf_chat#landing"

  get "/index", to: "pdf_chat#index"
  post "/ask", to: "pdf_chat#ask"
  post "/ask_voice", to: "pdf_chat#ask_voice"
  get "/incoming_call_voice", to: "pdf_chat#incoming_call_voice"
  get "/outgoing_call_voice", to: "pdf_chat#outgoing_call_voice"
  post "/ask_voice", to: "pdf_chat#ask_voice"
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/*
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest

  # Defines the root path route ("/")
  # root "posts#index"
end
