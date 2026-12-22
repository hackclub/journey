module Api
  module V1
    class UpdatesController < AuthenticatedController
      def index
        @updates = Update.joins(:project).map do |update|
          {
            text: update.text,
            id: update.id,
            attachment: update.attachment,
            project_id: update.project_id,
            slack_id: update.user.slack_id,
            created_at: update.created_at,
            updated_at: update.updated_at
          }
        end
        render json: @updates
      end

      def show
        @update = Update.joins(:project).find(params[:id])
        render json: {
          text: @update.text,
          id: @update.id,
          attachment: @update.attachment,
          project_id: @update.project_id,
          slack_id: @update.user.slack_id,
          created_at: @update.created_at,
          updated_at: @update.updated_at
        }
      end
    end
  end
end
