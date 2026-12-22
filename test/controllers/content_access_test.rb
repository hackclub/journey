require "test_helper"

class ContentAccessTest < ActionController::TestCase
  tests CommentsController
  self.fixture_table_names = []

  setup do
    @author = User.insert!({ slack_id: "author" }).rows.first.first
    @reader = User.insert!({ slack_id: "reader" }).rows.first.first
    @project = Project.insert!({ user_id: @author, banner: "banner" }).rows.first.first
    @update = Update.insert!({ user_id: @author, project_id: @project, text: "update" }).rows.first.first
    @comment = Comment.insert!({ user_id: @author, update_id: @update, text: "comment" }).rows.first.first
  end

  { Projects: :project, Updates: :update, Comments: :comment }.each do |resource, record|
    test "#{resource} require authentication and hide deleted projects" do
      @controller = Api::V1.const_get("#{resource}Controller").new
      id = instance_variable_get("@#{record}")
      get :index
      assert_response :unauthorized
      get :show, params: { id: id }
      assert_response :unauthorized

      session[:user_id] = @reader
      get :index
      assert_equal 1, response.parsed_body.size
      get :show, params: { id: id }
      assert_response :success

      Project.find(@project).update_column(:is_deleted, true)
      get :index
      assert_equal [], response.parsed_body
      get :show, params: { id: id }
      assert_response :not_found
    end
  end

  test "another user cannot delete a comment" do
    session[:user_id] = @reader
    assert_raises(ActiveRecord::RecordNotFound) do
      delete :destroy, params: { update_id: @update, id: @comment }
    end
    assert Comment.exists?(@comment)
  end

  test "the author can delete a comment" do
    session[:user_id] = @author
    delete :destroy, params: { update_id: @update, id: @comment }
    assert_redirected_to project_path(@project)
    assert_not Comment.exists?(@comment)
  end
end
