class Document
  EXTENSIONS = %w[.txt .pdf .docx .pptx .xlsx].freeze
  MAX_EXPANDED = 50.megabytes

  def initialize(name, bytes)
    @name, @bytes = name, bytes
  end

  def text
    result = case File.extname(@name).downcase
    when ".txt" then @bytes.dup.force_encoding("UTF-8").scrub
    when ".pdf" then PDF::Reader.new(StringIO.new(@bytes)).pages.map(&:text).join("\n\n")
    when ".docx" then office(%r{^word/document\.xml$})
    when ".pptx" then office(%r{^ppt/slides/slide\d+\.xml$})
    when ".xlsx" then office(%r{^xl/worksheets/sheet\d+\.xml$}, spreadsheet: true)
    else ApiError.invalid(:file, "unsupported file type")
    end
    result = result.delete("\u0000").strip
    ApiError.invalid(:file, "no text found") if result.empty?
    result
  rescue Zip::Error, PDF::Reader::MalformedPDFError, PDF::Reader::UnsupportedFeatureError, Nokogiri::XML::SyntaxError
    ApiError.invalid(:file, "Unable to parse document.")
  end

  def records(settings)
    DocumentEmbeddings.new(settings).call(@name, text)
  end

  private

  def office(pattern, spreadsheet: false)
    Zip::File.open_buffer(StringIO.new(@bytes)) do |zip|
      ApiError.invalid(:file, "expanded file too large") if zip.entries.sum(&:size) > MAX_EXPANDED
      shared = zip.find_entry("xl/sharedStrings.xml")
      strings = shared ? xml(shared).xpath("//si").map(&:text) : []
      return zip.entries.select { |entry| entry.name.match?(pattern) }.sort_by { |entry| entry.name[/\d+/].to_i }.map do |entry|
        doc = xml(entry)
        if spreadsheet
          doc.xpath("//row").map do |row|
            row.xpath("./c").map { |cell| cell["t"] == "s" ? strings[cell.text.to_i] : cell.text }.join("\t")
          end.join("\n")
        else
          doc.xpath("//p").map { |p| p.xpath(".//t").map(&:text).join }.join("\n")
        end
      end.join("\n\n")
    end
  end

  def xml(entry)
    Nokogiri::XML(entry.get_input_stream.read(MAX_EXPANDED)) { |config| config.strict.nonet }.remove_namespaces!
  end
end
