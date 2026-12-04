# Dev-only adjustments for GitHub Codespaces
if Rails.env.development? && ENV["CODESPACES"] == "true"
  # Example: forwarded URLs like https://<repo>-<user>-<port>.app.github.dev
  forwarding_domain = ENV["GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN"] # typically "app.github.dev"

  # Append allowed hosts ONLY if Host Authorization is enabled (config.hosts is an Array).
  # If it's nil, Host Authorization is disabled and we leave it alone.
  if Rails.application.config.hosts.is_a?(Array)
    if forwarding_domain.present?
      Rails.application.config.hosts << /\A.*\.#{Regexp.escape(forwarding_domain)}\z/
    end
    # Older/alternative preview domain
    Rails.application.config.hosts << /\A.*\.githubpreview\.dev\z/
  end

  # The port-forwarding proxy rewrites the Origin header to localhost, so the
  # origin check rejects every form post made through a forwarded URL. The
  # authenticity token is still verified.
  # A load hook, because ActionController::Base may already be loaded here.
  ActiveSupport.on_load(:action_controller_base) { self.forgery_protection_origin_check = false }

  # If you use the VS Code "Preview" (iframe), you need SameSite=None; Secure
  # Codespaces serves over HTTPS, so secure: true is OK here.
  # Re-declare the cookie store so we can set Codespaces-only cookie flags, but
  # keep Sure::SESSION_COOKIE_KEY (set in config/application.rb) so the cookie
  # name stays consistent with non-Codespaces boots. Do not read
  # session_options[:key] here as the "source of truth" — calling session_store
  # replaces those options, and this file used to hardcode "_app_session", which
  # diverged from Rails' default "_sure_session".
  Rails.application.config.session_store :cookie_store,
    key: Sure::SESSION_COOKIE_KEY,
    same_site: :none,
    secure: true
end
