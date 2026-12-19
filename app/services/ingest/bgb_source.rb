require "open-uri"
require "zip"

module Ingest
  # Fetches the official BGB XML from gesetze-im-internet.de.
  # Laws are public domain in Germany (§ 5 UrhG), so we may use them.
  # The download is cached in tmp/bgb.xml; BGB_XML_PATH points to your own file.
  class BgbSource
    URL = "https://www.gesetze-im-internet.de/bgb/xml.zip".freeze

    def initialize(cache_path: Rails.root.join("tmp/bgb.xml"))
      @cache_path = cache_path
    end

    def read
      return File.read(ENV["BGB_XML_PATH"]) if ENV["BGB_XML_PATH"].present?
      return @cache_path.read if @cache_path.exist?

      xml = download
      @cache_path.binwrite(xml)
      xml
    end

    private

    def download
      zip_data = URI.open(URL, "User-Agent" => "mietrecht-rag", &:read)
      xml = nil
      Zip::File.open_buffer(StringIO.new(zip_data)) do |zip|
        entry = zip.glob("*.xml").first or raise "Keine XML-Datei im ZIP gefunden"
        xml = entry.get_input_stream.read
      end
      xml
    end
  end
end
