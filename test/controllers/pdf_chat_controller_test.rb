require "test_helper"

class PdfChatControllerTest < ActionDispatch::IntegrationTest
  test "should get index" do
    get pdf_chat_index_url
    assert_response :success
  end

  test "should get ask" do
    get pdf_chat_ask_url
    assert_response :success
  end
end
