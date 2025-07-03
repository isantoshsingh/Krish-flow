require "test_helper"

class NotificationsControllerTest < ActionDispatch::IntegrationTest
  test "should get index" do
    get notifications_index_url
    assert_response :success
  end

  test "should get show" do
    get notifications_show_url
    assert_response :success
  end

  test "should get acknowledge" do
    get notifications_acknowledge_url
    assert_response :success
  end

  test "should get dismiss" do
    get notifications_dismiss_url
    assert_response :success
  end
end
