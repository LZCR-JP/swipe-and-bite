class ApplicationController < ActionController::Base
  allow_browser versions: :modern
  stale_when_importmap_changes

  before_action :configure_permitted_parameters,
                if: :devise_controller?

  helper_method :joined_plans

  protected

  def joined_plans
    @joined_plans ||= JoinedPlans.new(user: current_user, guest_tokens: (session[:guest_participants] || {}).values)
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
    devise_parameter_sanitizer.permit(:account_update, keys: [:name])
  end

  def default_url_options
    { host: ENV["DOMAIN"] || "localhost:3000" }
  end
end
