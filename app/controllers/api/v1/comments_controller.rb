module Api
  module V1
    class CommentsController < AuthenticatedController
      def index
        @comments = Comment.joins(update_record: :project).map do |comment|
          {
            text: comment.text,
            update_id: comment.update_id,
            slack_id: comment.user.slack_id,
            created_at: comment.created_at
          }
        end
        render json: @comments
      end

      def show
        @comment = Comment.joins(update_record: :project).find(params[:id])
        render json: {
          text: @comment.text,
          update_id: @comment.update_id,
          slack_id: @comment.user.slack_id,
          created_at: @comment.created_at
        }
      end
    end
  end
end
