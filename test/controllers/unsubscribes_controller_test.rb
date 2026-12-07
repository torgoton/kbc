require "test_helper"

class UnsubscribesControllerTest < ActionDispatch::IntegrationTest
  test "opening the link changes nothing; the button turns off that one type" do
    users(:chris).update!(preferences: { "email_events" => %w[your_turn chat] })
    token = Rails.application.message_verifier(:unsubscribe).generate([ users(:chris).id, "chat" ])
    get unsubscribe_url(token:)
    assert_response :success
    assert_select "form[method=post]"
    assert users(:chris).reload.email?("chat")
    post unsubscribe_url(token:)
    assert_not users(:chris).reload.email?("chat")
    assert users(:chris).email?("your_turn")
  end

  test "tampered token is refused politely" do
    post unsubscribe_url(token: "junk")
    assert_redirected_to root_path
    get unsubscribe_url
    assert_redirected_to root_path
  end

  test "a signed-in player sees the confirmation" do
    post session_url, params: { email_address: "chris@example.com", password: "password" }
    post unsubscribe_url(token: Rails.application.message_verifier(:unsubscribe).generate([ users(:chris).id, "chat" ]))
    follow_redirect!
    assert_select ".flash-notice", /Chat message/
  end
end
