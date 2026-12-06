# frozen_string_literal: true

require "base64"
require "json"
require "net/http"
require "openssl"
require "uri"

class AppStoreConnectClient
  API_BASE_URL = "https://api.appstoreconnect.apple.com"

  def initialize(issuer_id:, key_id:, private_key_path:)
    @issuer_id = issuer_id
    @key_id = key_id
    @private_key = OpenSSL::PKey.read(File.read(private_key_path))
  end

  def build_versions(bundle_id:, marketing_version:)
    app_response = get(
      "/v1/apps",
      "filter[bundleId]" => bundle_id,
      "fields[apps]" => "bundleId",
      "limit" => "2"
    )
    apps = app_response.fetch("data")
    raise "App Store Connect app not found for bundle ID #{bundle_id}" if apps.empty?
    raise "Multiple App Store Connect apps found for bundle ID #{bundle_id}" if apps.length > 1

    builds = get_all(
      "/v1/builds",
      "filter[app]" => apps.first.fetch("id"),
      "filter[preReleaseVersion.platform]" => "IOS",
      "filter[preReleaseVersion.version]" => marketing_version,
      "fields[builds]" => "version",
      "limit" => "200"
    )
    builds.map { |build| build.fetch("attributes").fetch("version") }
  end

  def get_all(path, query)
    response = get(path, query)
    resources = response.fetch("data")

    while (next_url = response.dig("links", "next"))
      response = request(URI(next_url))
      resources.concat(response.fetch("data"))
    end

    resources
  end

  def get(path, query)
    uri = URI.join(API_BASE_URL, path)
    uri.query = URI.encode_www_form(query)
    request(uri)
  end

  def post(path, data)
    request(URI.join(API_BASE_URL, path), data: data)
  end

  class RequestError < StandardError
    attr_reader :status

    def initialize(status)
      @status = Integer(status)
      super("App Store Connect request failed with HTTP #{status}")
    end
  end

  private

  def request(uri, data: nil)
    unless uri.scheme == "https" && uri.host == URI(API_BASE_URL).host && uri.port == 443
      raise ArgumentError, "Invalid App Store Connect request URL"
    end

    request = data ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
    if data
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(data)
    end
    request["Authorization"] = "Bearer #{token}"
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 30) do |http|
      http.request(request)
    end

    raise RequestError, response.code unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  end

  def token
    issued_at = Time.now.to_i
    header = { alg: "ES256", kid: @key_id, typ: "JWT" }
    payload = {
      iss: @issuer_id,
      iat: issued_at,
      exp: issued_at + 5 * 60,
      aud: "appstoreconnect-v1"
    }
    signing_input = [header, payload]
      .map { |part| base64url(JSON.generate(part)) }
      .join(".")
    signature = @private_key.sign(OpenSSL::Digest::SHA256.new, signing_input)

    "#{signing_input}.#{base64url(raw_ecdsa_signature(signature))}"
  end

  def raw_ecdsa_signature(der_signature)
    integers = OpenSSL::ASN1.decode(der_signature).value
    integers.map { |integer| integer.value.to_s(16).rjust(64, "0") }.join.then do |hex|
      [hex].pack("H*")
    end
  end

  def base64url(value)
    Base64.urlsafe_encode64(value, padding: false)
  end
end
