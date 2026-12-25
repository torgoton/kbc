# == Route Map
#
#                                   Prefix Verb   URI Pattern                                                                                       Controller#Action
#                                                 /assets                                                                                           Propshaft::Server
#                         unapproved_users GET    /users/unapproved(.:format)                                                                       users#unapproved
#                                    users POST   /users(.:format)                                                                                  users#create
#                                 new_user GET    /users/new(.:format)                                                                              users#new
#                                     user GET    /users/:id(.:format)                                                                              users#show
#                                join_game POST   /games/:id/join(.:format)                                                                         games#join
#                              action_game POST   /games/:id/action(.:format)                                                                       games#action
#                            end_turn_game POST   /games/:id/end_turn(.:format)                                                                     games#end_turn
#                                    games GET    /games(.:format)                                                                                  games#index
#                                          POST   /games(.:format)                                                                                  games#create
#                                 new_game GET    /games/new(.:format)                                                                              games#new
#                                edit_game GET    /games/:id/edit(.:format)                                                                         games#edit
#                                     game GET    /games/:id(.:format)                                                                              games#show
#                                          PATCH  /games/:id(.:format)                                                                              games#update
#                                          PUT    /games/:id(.:format)                                                                              games#update
#                                          DELETE /games/:id(.:format)                                                                              games#destroy
#                               home_index GET    /home/index(.:format)                                                                             home#index
#                                dashboard GET    /dashboard(.:format)                                                                              dashboard#index
#                              new_session GET    /session/new(.:format)                                                                            sessions#new
#                             edit_session GET    /session/edit(.:format)                                                                           sessions#edit
#                                  session GET    /session(.:format)                                                                                sessions#show
#                                          PATCH  /session(.:format)                                                                                sessions#update
#                                          PUT    /session(.:format)                                                                                sessions#update
#                                          DELETE /session(.:format)                                                                                sessions#destroy
#                                          POST   /session(.:format)                                                                                sessions#create
#                                passwords GET    /passwords(.:format)                                                                              passwords#index
#                                          POST   /passwords(.:format)                                                                              passwords#create
#                             new_password GET    /passwords/new(.:format)                                                                          passwords#new
#                            edit_password GET    /passwords/:token/edit(.:format)                                                                  passwords#edit
#                                 password GET    /passwords/:token(.:format)                                                                       passwords#show
#                                          PATCH  /passwords/:token(.:format)                                                                       passwords#update
#                                          PUT    /passwords/:token(.:format)                                                                       passwords#update
#                                          DELETE /passwords/:token(.:format)                                                                       passwords#destroy
#                       rails_health_check GET    /up(.:format)                                                                                     rails/health#show
#                                     root GET    /                                                                                                 home#index
#         turbo_recede_historical_location GET    /recede_historical_location(.:format)                                                             turbo/native/navigation#recede
#         turbo_resume_historical_location GET    /resume_historical_location(.:format)                                                             turbo/native/navigation#resume
#        turbo_refresh_historical_location GET    /refresh_historical_location(.:format)                                                            turbo/native/navigation#refresh
#            rails_postmark_inbound_emails POST   /rails/action_mailbox/postmark/inbound_emails(.:format)                                           action_mailbox/ingresses/postmark/inbound_emails#create
#               rails_relay_inbound_emails POST   /rails/action_mailbox/relay/inbound_emails(.:format)                                              action_mailbox/ingresses/relay/inbound_emails#create
#            rails_sendgrid_inbound_emails POST   /rails/action_mailbox/sendgrid/inbound_emails(.:format)                                           action_mailbox/ingresses/sendgrid/inbound_emails#create
#      rails_mandrill_inbound_health_check GET    /rails/action_mailbox/mandrill/inbound_emails(.:format)                                           action_mailbox/ingresses/mandrill/inbound_emails#health_check
#            rails_mandrill_inbound_emails POST   /rails/action_mailbox/mandrill/inbound_emails(.:format)                                           action_mailbox/ingresses/mandrill/inbound_emails#create
#             rails_mailgun_inbound_emails POST   /rails/action_mailbox/mailgun/inbound_emails/mime(.:format)                                       action_mailbox/ingresses/mailgun/inbound_emails#create
#           rails_conductor_inbound_emails GET    /rails/conductor/action_mailbox/inbound_emails(.:format)                                          rails/conductor/action_mailbox/inbound_emails#index
#                                          POST   /rails/conductor/action_mailbox/inbound_emails(.:format)                                          rails/conductor/action_mailbox/inbound_emails#create
#        new_rails_conductor_inbound_email GET    /rails/conductor/action_mailbox/inbound_emails/new(.:format)                                      rails/conductor/action_mailbox/inbound_emails#new
#            rails_conductor_inbound_email GET    /rails/conductor/action_mailbox/inbound_emails/:id(.:format)                                      rails/conductor/action_mailbox/inbound_emails#show
# new_rails_conductor_inbound_email_source GET    /rails/conductor/action_mailbox/inbound_emails/sources/new(.:format)                              rails/conductor/action_mailbox/inbound_emails/sources#new
#    rails_conductor_inbound_email_sources POST   /rails/conductor/action_mailbox/inbound_emails/sources(.:format)                                  rails/conductor/action_mailbox/inbound_emails/sources#create
#    rails_conductor_inbound_email_reroute POST   /rails/conductor/action_mailbox/:inbound_email_id/reroute(.:format)                               rails/conductor/action_mailbox/reroutes#create
# rails_conductor_inbound_email_incinerate POST   /rails/conductor/action_mailbox/:inbound_email_id/incinerate(.:format)                            rails/conductor/action_mailbox/incinerates#create
#                       rails_service_blob GET    /rails/active_storage/blobs/redirect/:signed_id/*filename(.:format)                               active_storage/blobs/redirect#show
#                 rails_service_blob_proxy GET    /rails/active_storage/blobs/proxy/:signed_id/*filename(.:format)                                  active_storage/blobs/proxy#show
#                                          GET    /rails/active_storage/blobs/:signed_id/*filename(.:format)                                        active_storage/blobs/redirect#show
#                rails_blob_representation GET    /rails/active_storage/representations/redirect/:signed_blob_id/:variation_key/*filename(.:format) active_storage/representations/redirect#show
#          rails_blob_representation_proxy GET    /rails/active_storage/representations/proxy/:signed_blob_id/:variation_key/*filename(.:format)    active_storage/representations/proxy#show
#                                          GET    /rails/active_storage/representations/:signed_blob_id/:variation_key/*filename(.:format)          active_storage/representations/redirect#show
#                       rails_disk_service GET    /rails/active_storage/disk/:encoded_key/*filename(.:format)                                       active_storage/disk#show
#                update_rails_disk_service PUT    /rails/active_storage/disk/:encoded_token(.:format)                                               active_storage/disk#update
#                     rails_direct_uploads POST   /rails/active_storage/direct_uploads(.:format)                                                    active_storage/direct_uploads#create

Rails.application.routes.draw do
  resources :users, only: [ :new, :create ] do
    collection do
      get :unapproved
    end
  end

  resources :games do
    get :preview, on: :collection
    member do
      get :replay
      get :copy
      post :copy, action: :create_copy
      post :join
      post :decline
      post :cancel
      post :action
      post :end_turn
      post :undo_move
      post :undo_max_moves
      post :select_action
      post :end_tile_action
      post :activate_tile
      post :remove_meeple
      post :select_meeple
      post :silo_choice
      post :choose_temple_piece
      post :skip_canoe
      post :confirm_canoe
      post :resign
      post :claim_victory
    end

    resources :chat_messages, only: [ :create ]
    resource :notes, only: :update
  end

  get "home/index"
  get "dashboard", to: "dashboard#index"
  get "credits", to: "credits#index"
  get "statistics", to: "statistics#index"

  resource :profile, only: :show do
    patch :settings
    patch :game_defaults
    patch :password
    post :test_notification
  end

  get "admin", to: "admin/dashboard#index"

  namespace :admin do
    resources :announcements do
      member { patch :toggle_pin }
    end
    resources :users, only: [ :show, :update ]
  end

  resources :announcements, only: [ :index ]

  get "hidden/icons", to: "hidden#icons"

  resource :session
  resource :unsubscribe, only: [ :show, :create ]
  resources :passwords, param: :token
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # 503 when live updates are dead (see CableHealthController).
  get "up/cable" => "cable_health#show"

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker, defaults: { format: :js }

  # Defines the root path route ("/")
  root "home#index"
end
