require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  test "connects with a valid signed session cookie" do
    session = users(:chris).sessions.create!
    cookies.signed[:session_id] = session.id

    connect

    assert_equal users(:chris), connection.current_user
  end

  test "rejects a connection without a valid session" do
    assert_reject_connection { connect }

    cookies.signed[:session_id] = 0
    assert_reject_connection { connect }
  end
end
