module Api
  module V1
    class AuthenticatedController < ApplicationController
      before_action :require_session
      rescue_from ActiveRecord::RecordNotFound do
        head :not_found
      end

      private

      def require_session
        head :unauthorized unless user_signed_in?
      end
    end
  end
end
