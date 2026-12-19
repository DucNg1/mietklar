require "application_system_test_case"

class QuestionsTest < ApplicationSystemTestCase
  test "shows the question form without calling the LLM" do
    visit root_path

    assert_selector "form"
    assert_field "q"
  end
end
