require "test_helper"

class LocaleTest < ActionDispatch::IntegrationTest
  # Records the language it was asked in; never calls the LLM.
  class FakeAnswerer
    attr_reader :language

    def call(_question, language:)
      @language = language
      Answerer::Answer.new(text: "Answer [§ 551 BGB].", sources: [], refused: false)
    end
  end

  def with_fake_answerer
    fake = FakeAnswerer.new
    Answerer.define_singleton_method(:new) { |*| fake }
    yield fake
  ensure
    Answerer.singleton_class.remove_method(:new)
  end

  test "German is the default, with a switch to English" do
    get "/"

    assert_select "html[lang=de]"
    assert_select ".brand__name", "Mietrecht-Assistent"
    assert_select "a.lang-switch[href=?]", "/?locale=en", text: /EN/
    assert_select "input[name=locale]", count: 0
  end

  test "English interface keeps the language in links and in the search form" do
    get "/?locale=en"

    assert_select "html[lang=en]"
    assert_select ".brand__name", "Tenancy Law Assistant"
    assert_select "a.lang-switch[href=?]", "/", text: /DE/
    assert_select "input[type=hidden][name=locale][value=en]"
    assert_select "a.topic__link[href*='locale=en']"
  end

  test "unknown languages fall back to German" do
    get "/?locale=xx"

    assert_select "html[lang=de]"
  end

  test "the answer is requested in the page language, and the switch keeps the question" do
    with_fake_answerer do |fake|
      get "/?locale=en&q=Deposit%3F"

      assert_equal "en", fake.language
      assert_select "a.lang-switch[href=?]", "/?q=Deposit%3F"
    end

    with_fake_answerer do |fake|
      get "/?q=Kaution%3F"
      assert_equal "de", fake.language
    end
  end

  test "both languages define the same translation keys" do
    keys = ->(hash, prefix = nil) {
      hash.flat_map { |k, v| v.is_a?(Hash) ? keys.(v, "#{prefix}#{k}.") : [ "#{prefix}#{k}" ] }
    }
    I18n.backend.send(:init_translations)
    translations = I18n.backend.send(:translations)

    assert_equal keys.(translations[:de][:questions]).sort, keys.(translations[:en][:questions]).sort
  end
end
