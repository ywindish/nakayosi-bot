require 'csv'
require 'json'
require 'net/http'
require 'uri'

image_dir = ENV.fetch('IMAGE_DIR')
base_url = "https://#{ENV.fetch('MASTODON_DOMAIN')}"
token = ENV.fetch('MASTODON_TOKEN')

def request(base_url, token, req_class, path, form: nil, multipart: false)
  uri = URI.join(base_url, path)
  req = req_class.new(uri)
  req['Authorization'] = "Bearer #{token}"
  req.set_form(form, multipart ? 'multipart/form-data' : 'application/x-www-form-urlencoded') if form

  res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') do |http|
    http.request(req)
  end
  raise "#{req.method} #{path} failed: #{res.code} #{res.body}" unless res.is_a?(Net::HTTPSuccess)

  JSON.parse(res.body)
end

metadata = CSV.read("#{image_dir}/data/4koma.tsv", col_sep: "\t", headers: true)
manga = metadata.each.to_a.sample

file_path = "#{image_dir}/#{manga['file_name']}"
message = "#なかよしおねえさんたちメモリアル\nその#{manga['num']}\n\n#{manga['caption']}"

media = File.open(file_path, 'rb') do |f|
  request(base_url, token, Net::HTTP::Post, '/api/v2/media',
          form: [['file', f, { filename: File.basename(file_path) }]], multipart: true)
end

# v2 media upload may be processed asynchronously; wait until it's ready.
10.times do
  break if media['url']

  sleep 1
  media = request(base_url, token, Net::HTTP::Get, "/api/v1/media/#{media['id']}")
end

request(base_url, token, Net::HTTP::Post, '/api/v1/statuses',
        form: [['status', message], ['media_ids[]', media['id']]])
