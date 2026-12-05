# A Zakat page that fails unexpectedly shows a calm "nothing was changed, try
# again" card instead of an error page, inside its Turbo frame when it was
# loaded lazily, and the error is still logged and reported. Errors Rails
# already answers well (not found, bad parameters) pass through untouched.
module ZakatErrorRecovery
  extend ActiveSupport::Concern

  PASS_THROUGH = [
    ActiveRecord::RecordNotFound,
    ActionController::ParameterMissing,
    ActionController::InvalidAuthenticityToken
  ].freeze

  class_methods do
    def recover_from_zakat_errors(**options)
      around_action :recover_from_zakat_errors, **options
    end
  end

  private
    def recover_from_zakat_errors
      yield
    rescue *PASS_THROUGH
      raise
    rescue StandardError => error
      report_zakat_error(error)
      @zakat_error_reference = request.request_id.to_s.first(8)
      @zakat_error_frame = request.headers["Turbo-Frame"]

      if @zakat_error_frame.present?
        render "zakat/error_frame", layout: false, status: :internal_server_error
      else
        render "zakat/error", layout: "application", status: :internal_server_error
      end
    end

    def report_zakat_error(error)
      Rails.logger.error("[Zakat] #{error.class}: #{error.message}\n#{Array(error.backtrace).first(10).join("\n")}")
      Sentry.capture_exception(error) if defined?(Sentry)
    end
end
