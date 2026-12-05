# frozen_string_literal: true

require_relative "app_store_connect_client"

module TestFlightBuildNumber
  module_function

  def next_number(existing_versions, offset:)
    raise ArgumentError, "offset must be positive" unless offset.positive?

    latest = existing_versions.map { |version| components(version) }.max
    latest_major = latest&.first || 0
    (latest_major + offset).to_s
  end

  def components(version)
    value = version.to_s
    unless value.match?(/\A\d+(?:\.\d+){0,2}\z/)
      raise ArgumentError, "invalid App Store build number: #{value.inspect}"
    end

    value.split(".").map(&:to_i).fill(0, value.count(".") + 1...3)
  end
end

if $PROGRAM_NAME == __FILE__
  required_environment = %w[
    APP_BUNDLE_ID
    APP_MARKETING_VERSION
    APP_STORE_CONNECT_ISSUER_ID
    APP_STORE_CONNECT_KEY_ID
    APP_STORE_CONNECT_PRIVATE_KEY_PATH
    BUILD_NUMBER_OFFSET
  ]
  missing = required_environment.select { |name| ENV[name].to_s.empty? }
  abort "Missing required environment variables: #{missing.join(', ')}" unless missing.empty?

  client = AppStoreConnectClient.new(
    issuer_id: ENV.fetch("APP_STORE_CONNECT_ISSUER_ID"),
    key_id: ENV.fetch("APP_STORE_CONNECT_KEY_ID"),
    private_key_path: ENV.fetch("APP_STORE_CONNECT_PRIVATE_KEY_PATH")
  )
  versions = client.build_versions(
    bundle_id: ENV.fetch("APP_BUNDLE_ID"),
    marketing_version: ENV.fetch("APP_MARKETING_VERSION")
  )
  puts TestFlightBuildNumber.next_number(
    versions,
    offset: Integer(ENV.fetch("BUILD_NUMBER_OFFSET"), 10)
  )
end
