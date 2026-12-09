# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("lib", __dir__))

gatherers_dir = File.join(__dir__, "lib", "relaton", "org", "gatherers")
Dir[File.join(gatherers_dir, "*.rb")].each { |f| require f }

# The gatherers' spec suite runs from its own directory, where the fixtures
# the specs read are committed: the relative fixture paths the specs take
# resolve against the directory the suite runs in.
desc "Run the gatherers' spec suite"
task :spec do
  dir = File.join(__dir__, "spec", "relaton", "org", "gatherers")
  ok = Dir.chdir(dir) { system("bundle exec rspec -I . .") }
  abort "spec failed" unless ok
end

task default: :spec

# The register of a body's units is one YAML file per unit, which is what
# gather:iso writes, so the previous snapshot a parse reads is the directory
# the previous run wrote. Where that directory lives is an open ruling
# (relaton/relaton#661), so no data set is committed here.
def records_in(dir)
  Dir[File.join(dir, "*.yaml")].map do |path|
    Relaton::Org::Unit.from_yaml(File.read(path, encoding: "UTF-8"))
  end
end

# The feed as it is published, or a file that holds a snapshot of it
def feed_content(source)
  uri = URI(source)
  uri.scheme ? Net::HTTP.get(uri) : File.read(source, encoding: "UTF-8")
end

desc "Parse the ISO Open Data feed of technical committees into unit " \
     "records: gather:iso[url,previous,out] takes the feed (the published " \
     "one by default), the directory of the previous snapshot's records and " \
     "the directory to write one YAML file per unit into"
task "gather:iso", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "gather:iso needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Iso
  content = feed_content(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(content, at: Time.now.utc.iso8601, previous: previous)
  puts "Wrote #{parser.write(units, args[:out]).length} unit records " \
       "to #{args[:out]}"
end

# A feed the datatracker states in pages, each naming the next: the records of
# every page, as one content a parse reads. It states a thousand groups at most
# in a page, and twenty of anything else unless a limit is asked for. A file
# that holds the records as they are is read as it is
def paged_content(url)
  records = []
  loop do
    page = JSON.parse(feed_content(url))
    records.concat(page.is_a?(Hash) ? page["objects"] : page)
    following = page.is_a?(Hash) && page["meta"]["next"]
    break unless following

    url = "#{Relaton::Org::Gatherers::Ietf::BASE}#{following}"
  end
  JSON.generate(records)
end

desc "Parse the IETF datatracker's register of groups into unit records: " \
     "gather:ietf[url,previous,out] takes the register (the published one " \
     "by default), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into. The changes of state " \
     "and the roles of a group are stated per group, so a run reads neither"
task "gather:ietf", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:ietf needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Ietf
  groups = paged_content(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  states = feed_content(parser::STATES_URL)
  types = feed_content(parser::TYPES_URL)
  units = parser.parse(
    groups,
    at: at,
    states: states,
    types: types,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(groups, at: at, states: states, types: types)
  File.write(File.join(args[:out], ".set_aside.json"),
             JSON.generate("count" => reading.set_aside.length))
  puts "Read #{JSON.parse(groups).length} groups, wrote #{written} unit " \
       "records to #{args[:out]} and set aside #{reading.set_aside.length} " \
       "rows the exclusions scheme holds as not units"
end

# The IEC list is published as a page and states its rows as HTML behind a
# challenge, so a run reads the rows in the form the parser takes them: a JSON
# array of one object per body, transcribed from the page at
# Relaton::Org::Gatherers::Iec::LIST_URL, from a file or a URL
desc "Parse the IEC list of committees into unit records: " \
     "gather:iec[url,previous,out] takes the rows of the list as the " \
     "parser reads them (a JSON array transcribed from the page), the " \
     "directory of the previous snapshot's records and the directory to " \
     "write one YAML file per unit into"
task "gather:iec", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:iec needs the rows of the list" unless args[:url]
  abort "gather:iec needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Iec
  content = feed_content(args[:url])
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(content, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{JSON.parse(content).length} rows, wrote #{written} unit " \
       "records to #{args[:out]}"
end

# A page of an Oracle APEX application, read in the session a cookie names, and
# the session the response set: the pages a page links to carry a checksum of
# the session their links were minted in, so a run reads them in one session
CEN_DELAY = 1

def apex_page(url, cookie = nil)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["Cookie"] = cookie if cookie
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                             open_timeout: 30, read_timeout: 60) do |http|
    http.request(request)
  end
  [response.body, response["set-cookie"] || cookie]
end

# The addresses a page states by the links that name the items given, as the
# page's own address resolves them: an APEX link carries a checksum of its
# session, so it is followed as the page states it and never built
def apex_links(page, url, items)
  Moxml.new.parse_html(page).xpath("//a[@href]").filter_map do |link|
    href = link["href"]
    next unless items.all? { |item| href.include?(item) }

    URI.join(url, href).to_s
  end.uniq
end

# The pages of one register read in the session the register minted: the
# active view with the address it was read at, the disbanded view with the
# address it was read at where the register stated the link to it, and the
# cookie the session carries, which every page read in the session threads
ApexRegisterPages = Struct.new(:listing, :address, :disbanded,
                               :disbanded_address, :cookie)

# The pages of one register: its active view, as the published listing or the
# file that holds it, and the disbanded view, read by the link the listing
# states in the session it minted it in. The session the listing minted is
# returned with the pages: the record and the structure pages of a body are
# read in it too, so a run threads the cookie the register set to every page
# it reads
def apex_register_pages(register, url)
  source = url || register[:feed_url]
  listing, cookie =
    URI(source).scheme ? apex_page(source) : [feed_content(source), nil]
  address = URI(source).scheme ? source : register[:feed_url]
  link = cookie &&
    apex_links(listing, address, %w[FSP_DISB,FSP_LANG_ID:YES]).first
  disbanded, cookie = link ? apex_page(link, cookie) : [nil, cookie]
  ApexRegisterPages.new(listing, address, disbanded, link, cookie)
end

desc "Parse the CEN and CENELEC APEX registers of technical bodies into unit " \
     "records: gather:cen[url,previous,out] takes the CEN register (the " \
     "published one by default, or a file that holds its active view; the " \
     "CENELEC register is read as published beside it), the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. Each register's disbanded view is read by the link the " \
     "register states, in the session the register minted it in, so a file " \
     "states none of it. The scope and the secretariat of a body and the " \
     "bodies under it are stated per body, so a run reads each body's record " \
     "and structure page by the checksummed link the register's pages state " \
     "for it, in the session the register minted"
task "gather:cen", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "moxml"
  require "net/http"
  abort "gather:cen needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Cen
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  units = parser::REGISTERS.keys.flat_map do |body|
    register = parser::REGISTERS.fetch(body)
    pages = apex_register_pages(register, body == "cen" ? args[:url] : nil)
    parsed = parser.parse(pages.listing, at: at, body: body,
                                         disbanded: pages.disbanded,
                                         previous: previous)
    ids = parsed.filter_map do |unit|
      identifier = unit.identifiers.find { |i| i.scheme == "#{body}-org-id" }
      identifier.notation[/\A\d+\z/] && identifier.notation
    end
    records = {}
    structures = {}
    record_links = apex_record_links(register, pages)
    @cen_cookie = pages.cookie
    ids.each do |id|
      link = record_links[id]
      next unless link

      sleep CEN_DELAY
      record, @cen_cookie = apex_page(link, @cen_cookie)
      records[id] = record
      structure_link = apex_body_link(record, link,
                                      apex_page_path(register[:structure_url]),
                                      id)
      next unless structure_link

      sleep CEN_DELAY
      structure, @cen_cookie = apex_page(structure_link, @cen_cookie)
      structures[id] = structure
    end
    parser.parse(pages.listing, at: at, body: body,
                                disbanded: pages.disbanded,
                                previous: previous, records: records,
                                structures: structures)
  end
  written = parser.write(units, args[:out]).length
  puts "Wrote #{written} unit records to #{args[:out]}"
end

# The f?p path a register states one of its pages under, which the links a
# page states to that page carry
def apex_page_path(template)
  template[/f\?p=\d+:\d+::/]
end

# The checksummed link a page states to one body's page of a register, by the
# path the register states that page under and the FSP_ORG_ID it addresses
# the body by: an APEX link carries a checksum of the session it was minted
# in, so it is followed as the page states it and never built
def apex_body_link(page, url, path, id)
  Moxml.new.parse_html(page).xpath("//a[@href]").filter_map do |link|
    href = link["href"]
    stated = href[/FSP_ORG_ID(?:,FSP_LANG_ID)?:(\d+)/, 1]
    next unless href.include?(path) && stated == id

    URI.join(url, href).to_s
  end.uniq.first
end

# The checksummed record-page link of each body the pages of a register
# state, by the FSP_ORG_ID the register addresses it by: the active view
# states one for the bodies it lists, the disbanded view for the bodies it
# holds
def apex_record_links(register, pages)
  path = apex_page_path(register[:record_url])
  [[pages.listing, pages.address], [pages.disbanded, pages.disbanded_address]]
    .filter_map { |(view, url)| [apex_links(view, url, [path]), url] if view }
    .each_with_object({}) do |(links, url), record_links|
      links.each do |link|
        id = link[/FSP_ORG_ID(?:,FSP_LANG_ID)?:(\d+)/, 1]
        record_links[id] ||= link
      end
    end
end

# The pages of the public listing's AJAX result, each naming the next by the
# page it asks for: the contents a parse reads, in the order the listing
# states them. A file that holds one page's response as it is is read as it is
def etsi_group_pages
  parser = Relaton::Org::Gatherers::Etsi
  pages = []
  page = 1
  loop do
    content = feed_content(format(parser::GROUPS_DATA_URL, page: page))
    pages << content
    following = page + 1
    break unless JSON.parse(content)["results"].to_s
                    .include?("sf_paged=#{following}")

    page = following
  end
  pages
end

desc "Parse ETSI's registers of technical bodies into unit records: " \
     "gather:etsi[url,previous,out] takes the selector's page (the " \
     "published one by default, or a file that holds it), the directory of " \
     "the previous snapshot's records and the directory to write one YAML " \
     "file per unit into. The closed register and the pages of the public " \
     "listing are read beside the selector, so a run reads them as published"
task "gather:etsi", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:etsi needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Etsi
  listing = feed_content(args[:url] || parser::FEED_URL)
  closed = feed_content(parser::CLOSED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  groups = etsi_group_pages
  at = Time.now.utc.iso8601
  reading = parser::Snapshot.new(listing, closed: closed, groups: groups,
                                          at: at)
  units = parser.parse(listing,
                       closed: closed,
                       groups: groups,
                       at: at,
                       previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{reading.rows.length} rows of the registers, wrote #{written} " \
       "unit records to #{args[:out]} and set aside " \
       "#{reading.set_aside.length} rows and cards the registers hold as " \
       "not units"
end

# A reading of the 3GPP site is a directory of JSON files, one per page read: a
# page of groups holds the page, the word it states for the status of the
# groups it lists and one row per group, and a history of officials holds the
# page, the code it names the group by and one row per officer. The pages are
# HTML tables and page-builder markup the site serializes no other way, so the
# step from a page to its rows is not carried here
def three_gpp_readings(dir)
  Dir[File.join(dir, "*.json")].map do |path|
    File.read(path, encoding: "UTF-8")
  end.partition { |content| JSON.parse(content).key?("groups") }
end

desc "Parse the 3GPP site into unit records: " \
     "gather:3gpp[source,previous,out] takes the directory of the " \
     "readings (one JSON file per page of groups and per history of " \
     "officials), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into"
task "gather:3gpp", %i[source previous out] do |_t, args|
  require "relaton/org"
  require "json"
  unless args[:source] && args[:out]
    abort "gather:3gpp needs a directory to read and one to write into"
  end

  parser = Relaton::Org::Gatherers::ThreeGpp
  pages, officials = three_gpp_readings(args[:source])
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(
    pages,
    at: Time.now.utc.iso8601,
    officials: officials,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  puts "Read #{pages.length} pages of groups and #{officials.length} " \
       "histories of officials, wrote #{written} unit records to #{args[:out]}"
end

# A register or a vocabulary of the OGC site, which its WordPress REST API
# states in pages of a hundred records at most: the records of every page, as
# one content a parse reads. It states ten records in a page where a reader asks
# for none, and names no next page in the body of one
def wordpress_content(url)
  records = []
  (1..).each do |page|
    read = JSON.parse(feed_content("#{url}?per_page=100&page=#{page}"))
    break unless read.is_a?(Array)

    records.concat(read)
    break if read.length < 100
  end
  JSON.generate(records)
end

desc "Parse the OGC working groups into unit records: gather:ogc[out] " \
     "fetches the two registers the site publishes and the two taxonomies " \
     "their records state an area by, and writes one YAML file per unit into " \
     "the directory given"
task "gather:ogc", %i[out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:ogc needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Ogc
  swg = parser::REGISTERS.fetch("standards-working-gr")
  dwg = parser::REGISTERS.fetch("groups")
  units = parser.parse(
    wordpress_content(swg[:page]),
    wordpress_content(dwg[:page]),
    at: Time.now.utc.iso8601,
    swg_areas: wordpress_content(swg[:areas_page]),
    dwg_areas: wordpress_content(dwg[:areas_page]),
  )
  puts "Wrote #{parser.write(units, args[:out]).length} unit records " \
       "to #{args[:out]}"
end

# The two taxonomies a parse of the OASIS register reads beside it: the terms
# of each, as one content. The API states ten terms in a page unless a limit
# is asked for, and the vocabularies outgrow that as the body adds kinds, so
# a run asks for a page of a hundred of each
def oasis_vocabularies(parser)
  [parser::STATUSES_URL, parser::TYPES_URL].map do |url|
    feed_content("#{url}?per_page=100")
  end
end

desc "Parse the OASIS project committee register into unit records: " \
     "gather:oasis[url,previous,out] takes the register (the published " \
     "one by default), the directory of the previous snapshot's records and " \
     "the directory to write one YAML file per unit into. The register " \
     "states a unit's status and kind as terms of two taxonomies, so a run " \
     "reads them beside it"
task "gather:oasis", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:oasis needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Oasis
  statuses, types = oasis_vocabularies(parser)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(
    wordpress_content(args[:url] || parser::FEED_URL),
    at: Time.now.utc.iso8601,
    statuses: statuses,
    types: types,
    previous: previous,
  )
  written = parser.write(units, args[:out]).length
  puts "Read #{units.length} committees, wrote #{written} unit records " \
       "to #{args[:out]}"
end

# The register of groups the W3C API states in pages of references, each page
# naming the next, and in one response per group, which the reference names:
# the pages, then the responses of the groups the pages name, as one reading a
# parse takes
def w3c_reads(url)
  pages = w3c_pages(url)
  hrefs = pages.flat_map { |page| JSON.parse(page) }
               .flat_map { |page| page.dig("_links", "groups") || [] }
               .map { |entry| entry["href"] }
  [pages, hrefs.map { |href| feed_content(href) }]
end

# The pages of the register the first page leads to
def w3c_pages(url)
  pages = []
  loop do
    pages << (page = feed_content(url))
    url = JSON.parse(page).dig("_links", "next", "href")
    break unless url
  end
  pages
end

desc "Parse the W3C API's register of groups into unit records: " \
     "gather:w3c[url,previous,out] takes the register (the published one " \
     "by default), the directory of the previous snapshot's records and the " \
     "directory to write one YAML file per unit into"
task "gather:w3c", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:w3c needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::W3c
  pages, groups = w3c_reads(args[:url] || parser::INDEX_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  units = parser.parse(pages, groups, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, groups, at: at)
  puts "Read #{pages.length} pages naming #{reading.hrefs.length} groups, " \
       "wrote #{written} unit records to #{args[:out]} and set aside " \
       "#{reading.unread.length} groups the reading did not read"
end

# A page of the ECSS site, read the way the site answers it: a reader it
# does not name is left waiting by its gateway, so a run names a browser,
# follows the redirects the site states and waits where the site stalls
ECSS_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 " \
                  "Safari/537.36"

def ecss_page(url)
  uri = URI(url)
  5.times do
    response = ecss_read(uri)
    case response
    when Net::HTTPSuccess then return response.body
    when Net::HTTPRedirection
      uri = URI.join(uri, response["location"])
    end
    sleep 5
  end
  abort "gather:ecss could not read #{url}"
end

def ecss_read(uri)
  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = ECSS_USER_AGENT
    http.request(request)
  end
end

desc "Parse the ECSS organization pages into unit records: " \
     "gather:ecss[url,previous,out] takes the site the pages are read " \
     "from (https://ecss.nl by default), the directory of the previous " \
     "snapshot's records and the directory to write one YAML file per unit " \
     "into. The seats the boards state are stated per body, so a run reads " \
     "none"
task "gather:ecss", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:ecss needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Ecss
  base = args[:url] || parser::BASE
  contents = parser::PAGES.to_h do |key, page|
    [key, ecss_page(URI.join("#{base}/", page[:path]).to_s)]
  end
  previous = if args[:previous] && !args[:previous].empty?
               records_in(args[:previous])
             else
               []
             end
  at = Time.now.utc.iso8601
  units = parser.parse(contents, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  set_aside = parser::Snapshot.new(contents, at: at).set_aside
  File.write(File.join(args[:out], ".set_aside.json"), JSON.generate(set_aside))
  puts "Read #{contents.length} pages of the ECSS site, wrote #{written} " \
       "unit records to #{args[:out]} and set aside " \
       "#{set_aside.sum { |row| row['count'] }} rows that are no units"
end

# The pages a run of the ITU parser reads, which the two sectors state on
# pages of their own: the study groups page of each study period the lists
# application still serves, and for each study group it constitutes the
# structure and the management list the application keys by the group and
# the period
ITU_T_LISTS = "https://www.itu.int/net4/ITU-T/lists"
ITU_T_PAGES = "https://www.itu.int/en/ITU-T"
ITU_R_PAGES = "https://www.itu.int/en/ITU-R"
ITU_T_PERIODS = { "2025-2028" => 18, "2022-2024" => 17 }.freeze

# A page of ITU, which answers a plain read with a redirect to the page itself:
# a run follows the redirects and names the page it asked for
def itu_page(url)
  uri = URI(url)
  response = Net::HTTP.get_response(uri)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri)
  end
  Relaton::Org::Gatherers::Itu::Page.new(url: url, content: response.body)
end

# The study groups a study groups page constitutes for a study period, by the
# links it makes to their pages
def itu_study_groups_in(page, period)
  Moxml.new.parse_html(page.content).root
    .xpath(".//a[contains(@href,\"studygroups/\")]")
    .filter_map { |link| link["href"][%r{studygroups/#{period}/(\d+)/}, 1] }
    .uniq
end

def itu_t_pages
  indexes = ITU_T_PERIODS.keys.map do |years|
    path = years == "2025-2028" ? "Pages" : "#{years}/Pages"
    itu_page("#{ITU_T_PAGES}/studygroups/#{path}/default.aspx")
  end
  groups = indexes.each_with_index.flat_map do |page, index|
    itu_study_groups_in(page, ITU_T_PERIODS.keys[index])
      .map { |group| [group, ITU_T_PERIODS.values[index]] }
  end
  lists = %w[sgstructure mgmt].to_h do |list|
    [list, groups.map do |group, number|
      itu_page("#{ITU_T_LISTS}/#{list}.aspx?Group=#{group}&Period=#{number}")
    end]
  end
  {
    index: indexes,
    structures: lists["sgstructure"],
    managements: lists["mgmt"],
    histories: [
      itu_page("#{ITU_T_PAGES}/studygroups/2022-2024/09/Pages/default.aspx"),
      itu_page("#{ITU_T_PAGES}/studygroups/2025-2028/17/Pages/history.aspx"),
    ],
    focus_groups: [itu_page("#{ITU_T_PAGES}/focusgroups/Pages/default.aspx")],
    concluded: [itu_page("#{ITU_T_PAGES}/focusgroups/Pages/concluded.aspx")],
  }
end

def itu_r_pages
  index = itu_page("#{ITU_R_PAGES}/study-groups/Pages/default.aspx")
  root = Moxml.new.parse_html(index.content).root
  groups = root.xpath('.//a[contains(@href,"/go/ITU-R/sg")]')
  {
    index: [index],
    structures: groups.filter_map do |link|
      group = link["href"][%r{/sg(\d+)\z}, 1]
      itu_page("#{ITU_R_PAGES}/study-groups/rsg#{group}")
    end,
    disbanded: [
      itu_page("#{ITU_R_PAGES}/study-groups/Pages/Disbanded-Groups.aspx"),
    ],
  }
end

desc "Parse the structure ITU publishes per study period into unit records: " \
     "gather:itu[out,sector,previous] takes the directory to write one " \
     "YAML file per unit into, the register to write (itu-t or itu-r: the " \
     "two sectors are two registers of one body and state their structure " \
     "on different pages) and the directory of the previous snapshot's records"
task "gather:itu", %i[out sector previous] do |_t, args|
  require "relaton/org"
  require "moxml"
  require "net/http"
  abort "gather:itu needs a directory to write into" unless args[:out]
  abort "gather:itu needs a sector, itu-t or itu-r" unless args[:sector]

  at = Time.now.utc.iso8601
  sector = args[:sector]
  pages = sector == "itu-t" ? itu_t_pages : itu_r_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  parser = Relaton::Org::Gatherers::Itu
  units = parser.parse(pages, at: at, sector: sector, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, at: at, sector: sector)
  File.write(File.join(args[:out], ".set_aside.json"),
             JSON.generate("count" => reading.set_aside.length))
  puts "Wrote #{written} unit records to #{args[:out]} and set aside " \
       "#{reading.set_aside.length} rows the vocabularies hold no role and " \
       "no kind for"
end

# A page of the ASTM site, which answers a plain read with 403 unless the
# reader names a browser, and answers a page that moved with a redirect: a run
# sends a browser's user agent, follows the redirects, names the page it asked
# for, and waits a beat between reads
ASTM_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) " \
                  "Chrome/131.0.0.0 Safari/537.36"
ASTM_DELAY = 1

def astm_page(url)
  sleep ASTM_DELAY
  uri = URI(url)
  response = Net::HTTP.get_response(uri, "User-Agent" => ASTM_USER_AGENT)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri, "User-Agent" => ASTM_USER_AGENT)
  end
  unless response.is_a?(Net::HTTPSuccess)
    abort "gather:astm could not read #{url}: #{response.code}"
  end

  Relaton::Org::Gatherers::Astm::Page.new(url: url, content: response.body)
end

# The pages of one reading: the listing, and for each committee it states the
# committee's page, the pages of its scope and of its subcommittees that the
# committee page links to, and the page of each subcommittee the subcommittee
# listing links to. The officers pages a committee page links to are never
# read: the register names no person
def astm_pages(listing_url)
  parser = Relaton::Org::Gatherers::Astm
  listing = astm_page(listing_url)
  pages = [listing]
  parser.committee_pages_in(listing).each do |url|
    committee = astm_page(url)
    pages << committee
    links = parser.links_in(committee)
    pages << astm_page(links[:scope]) if links[:scope]
    next unless links[:subcommittees]

    subcommittees = astm_page(links[:subcommittees])
    pages << subcommittees
    parser.jurisdiction_pages_in(subcommittees).each do |page|
      pages << astm_page(page)
    end
  end
  pages
end

desc "Parse the ASTM International register of technical committees into " \
     "unit records: gather:astm[url,previous,out] takes the listing of " \
     "the committees (the published one by default), the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. A run follows the pages the listing and the committee " \
     "pages link to, and never the officers pages"
task "gather:astm", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "gather:astm needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Astm
  pages = astm_pages(args[:url] || parser::FEED_URL)
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(pages, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Read #{pages.length} pages, wrote #{written} unit records to " \
       "#{args[:out]}"
end

# A page of the IEEE SA site, which answers a plain read with a challenge
# unless the reader names a browser, and a page that moved with a redirect: a
# run sends a browser's user agent, follows the redirects, names the page it
# asked for, and waits a beat between reads
IEEE_USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                  "AppleWebKit/537.36 (KHTML, like Gecko) " \
                  "Chrome/131.0.0.0 Safari/537.36"
IEEE_DELAY = 1

def ieee_page(url)
  sleep IEEE_DELAY
  uri = URI(url)
  response = Net::HTTP.get_response(uri, "User-Agent" => IEEE_USER_AGENT)
  while (location = response["location"])
    uri = URI.join(uri, location)
    response = Net::HTTP.get_response(uri, "User-Agent" => IEEE_USER_AGENT)
  end
  unless response.is_a?(Net::HTTPSuccess)
    abort "gather:ieee could not read #{url}: #{response.code}"
  end

  Relaton::Org::Gatherers::Ieee::Page.new(url: url, content: response.body)
end

# The pages of one reading: the page of the Board, the page of each standing
# committee of the Board that the Board's page states, the listing of the
# Industry Connections and the site of the 802 committee. The activity pages
# the listing links to are never followed: the listing states the activities,
# and the register names no person
def ieee_pages
  parser = Relaton::Org::Gatherers::Ieee
  sasb = ieee_page(parser::SASB_URL)
  pages = [sasb, *parser.committee_pages_in(sasb).map { |url| ieee_page(url) }]
  pages << ieee_page(parser::IC_GROUPS_URL)
  pages << ieee_page(parser::LMSC_URL)
  pages
end

desc "Parse the organizational structure IEEE SA publishes into unit " \
     "records: gather:ieee[previous,out] takes the directory of the " \
     "previous snapshot's records and the directory to write one YAML file " \
     "per unit into. A run reads the page of the Board and the pages of its " \
     "standing committees it states, the listing of the Industry " \
     "Connections and the site of the 802 committee, and never the officers " \
     "the pages state"
task "gather:ieee", %i[previous out] do |_t, args|
  require "relaton/org"
  require "net/http"
  abort "gather:ieee needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Ieee
  pages = ieee_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  at = Time.now.utc.iso8601
  units = parser.parse(pages, at: at, previous: previous)
  written = parser.write(units, args[:out]).length
  reading = parser::Snapshot.new(pages, at: at)
  counts = units.group_by { |unit| unit.kind.shared }
                .transform_values(&:length)
                .sort.map { |kind, count| "#{kind}: #{count}" }.join(", ")
  puts "Read #{pages.length} pages, wrote #{written} unit records to " \
       "#{args[:out]} (#{counts}) and set aside " \
       "#{reading.set_aside.sum { |row| row['count'] }} rows that name the " \
       "people the pages state and no record carries"
end

# The pages the UN and UNECE publish, read from a directory of captures: one
# file per page, named by the name a source states it under, and a sources.json
# that states the address each capture was taken from where the capture was
# taken from an archive or a mirror rather than the page itself
def un_captured_pages(source)
  keys = un_page_keys
  Relaton::Org::Gatherers::Un::PAGES.to_h do |name, published|
    path = File.join(source, "#{name}.html")
    abort "gather:un needs #{path} in the directory it reads" unless
      File.exist?(path)

    stated = JSON.parse(File.read(File.join(source, "sources.json")))[name] if
      File.exist?(File.join(source, "sources.json"))
    [keys.fetch(name), [un_page(stated || published, path)]]
  end
end

# The pages the UN and UNECE publish, fetched as a run fetches them: a plain
# fetch of unece.org answers with a verification page, so a fetch that read
# one is aborted and the runner captures the pages instead
def un_fetched_pages
  Relaton::Org::Gatherers::Un::PAGES.to_h do |_name, url|
    content = un_fetch(url)
    next unless content.include?("Attention Required!")

    abort "gather:un read a verification page, not #{url}. Capture the " \
          "pages into a directory and pass the directory as the url argument"
  end

  keys = un_page_keys
  Relaton::Org::Gatherers::Un::PAGES.to_h do |name, url|
    [keys.fetch(name), [un_page(url)]]
  end
end

# The class of page a reading reads each page as, by the name a source
# states it under
def un_page_keys
  Relaton::Org::Gatherers::Un::Snapshot::FEEDS.to_h { |key, feed| [feed, key] }
end

def un_page(url, path = nil, content = nil)
  Relaton::Org::Gatherers::Un::Page.new(
    url: url, content: content || File.read(path, encoding: "UTF-8"),
  )
end

def un_fetch(url)
  uri = URI(url)
  request = Net::HTTP::Get.new(uri)
  request["User-Agent"] = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " \
                          "AppleWebKit/537.36 (KHTML, like Gecko) " \
                          "Chrome/120.0.0.0 Safari/537.36"
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
    http.request(request)
  end
  response.body
end

desc "Parse the organizational structure the UN and UNECE publish into unit " \
     "records: gather:un[url,previous,out] takes a directory of captured " \
     "pages (one file per page, named by the name a source states it under, " \
     "with a sources.json stating the address each capture was taken from " \
     "where the capture came from an archive), the directory of the previous " \
     "reading's records and the directory to write one YAML file per unit " \
     "into. Without a directory the run fetches the pages live"
task "gather:un", %i[url previous out] do |_t, args|
  require "relaton/org"
  require "json"
  require "net/http"
  abort "gather:un needs a directory to write into" unless args[:out]

  parser = Relaton::Org::Gatherers::Un
  pages = args[:url] ? un_captured_pages(args[:url]) : un_fetched_pages
  previous = args[:previous] ? records_in(args[:previous]) : []
  units = parser.parse(pages, at: Time.now.utc.iso8601, previous: previous)
  written = parser.write(units, args[:out]).length
  puts "Wrote #{written} unit records to #{args[:out]}"
end
