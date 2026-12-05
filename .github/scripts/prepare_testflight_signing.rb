# frozen_string_literal: true

require "fileutils"
require "time"
require_relative "app_store_connect_client"

class TestFlightSigning
  TARGETS = ["Sure", "Sure Watch", "Sure FinanceKit Background"].freeze
  PROFILE_TYPE = "IOS_APP_STORE"

  def initialize(client:, fingerprint:, team_id:, now: Time.now)
    @client = client
    @fingerprint = fingerprint
    @team_id = team_id
    @now = now
  end

  def prepare(project, profiles_directory:, release_entitlements:)
    certificate = distribution_certificate
    existing_profiles = distribution_profiles
    export_profiles = {}
    FileUtils.mkdir_p(profiles_directory)

    TARGETS.each do |target_name|
      settings = project.fetch("targets").fetch(target_name).fetch("settings")
      bundle_identifier = settings.fetch("base").fetch("PRODUCT_BUNDLE_IDENTIFIER")
      bundle_id = find_bundle_id(bundle_identifier)
      profile = matching_profile(existing_profiles, bundle_id, certificate) ||
        create_profile(bundle_identifier, bundle_id, certificate)
      details = @client.get("/v1/profiles/#{profile.fetch('id')}", "fields[profiles]" => "uuid,profileContent")
      attributes = details.fetch("data").fetch("attributes")
      uuid = attributes.fetch("uuid")
      raise "Invalid App Store profile UUID for #{bundle_identifier}" unless uuid.match?(/\A[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}\z/i)

      File.binwrite(File.join(profiles_directory, "#{uuid}.mobileprovision"), Base64.strict_decode64(attributes.fetch("profileContent")))
      export_profiles[bundle_identifier] = uuid
      settings.fetch("configs").fetch("Release").merge!(
        "CODE_SIGN_STYLE" => "Manual",
        "CODE_SIGN_IDENTITY" => @fingerprint,
        "DEVELOPMENT_TEAM" => @team_id,
        "PROVISIONING_PROFILE_SPECIFIER" => uuid
      )
    end

    project.fetch("targets").fetch("Sure").fetch("settings").fetch("base")
      .store("CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]", release_entitlements)

    {
      "method" => "app-store-connect",
      "destination" => "upload",
      "signingStyle" => "manual",
      "signingCertificate" => @fingerprint,
      "teamID" => @team_id,
      "provisioningProfiles" => export_profiles,
      "manageAppVersionAndBuildNumber" => false,
      "uploadSymbols" => true
    }
  end

  private

  def distribution_certificate
    certificates = @client.get_all(
      "/v1/certificates",
      "filter[certificateType]" => "DISTRIBUTION,IOS_DISTRIBUTION",
      "fields[certificates]" => "certificateContent",
      "limit" => "200"
    )
    match = certificates.find do |certificate|
      content = certificate.fetch("attributes").fetch("certificateContent")
      OpenSSL::Digest::SHA1.hexdigest(Base64.strict_decode64(content)).upcase == @fingerprint
    end
    raise "The imported distribution certificate is not available in App Store Connect for this team" unless match

    match.fetch("id")
  end

  def distribution_profiles
    @client.get_all(
      "/v1/profiles",
      "filter[profileType]" => PROFILE_TYPE,
      "filter[profileState]" => "ACTIVE",
      "include" => "bundleId,certificates",
      "fields[profiles]" => "expirationDate,bundleId,certificates",
      "fields[bundleIds]" => "identifier",
      "fields[certificates]" => "certificateType",
      "limit" => "200"
    )
  end

  def find_bundle_id(bundle_identifier)
    response = @client.get("/v1/bundleIds", "filter[identifier]" => bundle_identifier, "fields[bundleIds]" => "identifier")
    bundle = response.fetch("data").find { |entry| entry.fetch("attributes").fetch("identifier") == bundle_identifier }
    raise "Bundle ID #{bundle_identifier} is not registered on this Apple team" unless bundle

    bundle.fetch("id")
  end

  def matching_profile(profiles, bundle_id, certificate_id)
    profiles.find do |profile|
      profile.dig("relationships", "bundleId", "data", "id") == bundle_id &&
        profile.dig("relationships", "certificates", "data")&.any? { |certificate| certificate.fetch("id") == certificate_id } &&
        Time.iso8601(profile.fetch("attributes").fetch("expirationDate")) > @now
    end
  end

  def create_profile(bundle_identifier, bundle_id, certificate_id)
    @client.post("/v1/profiles", {
      data: {
        type: "profiles",
        attributes: { name: "Swift Sure CI #{bundle_identifier} #{certificate_id}", profileType: PROFILE_TYPE },
        relationships: {
          bundleId: { data: { type: "bundleIds", id: bundle_id } },
          certificates: { data: [{ type: "certificates", id: certificate_id }] }
        }
      }
    }).fetch("data")
  rescue AppStoreConnectClient::RequestError => error
    # Another release job may have created the same profile after we listed profiles.
    if error.status == 409
      existing = matching_profile(distribution_profiles, bundle_id, certificate_id)
      return existing if existing
    end
    raise "Could not create an App Store profile for #{bundle_identifier}: #{error.message}"
  end
end

if $PROGRAM_NAME == __FILE__
  project_path, export_path, release_entitlements = ARGV
  abort "Usage: prepare_testflight_signing.rb PROJECT_JSON EXPORT_JSON RELEASE_ENTITLEMENTS" unless ARGV.length == 3

  client = AppStoreConnectClient.new(
    issuer_id: ENV.fetch("APP_STORE_CONNECT_ISSUER_ID"),
    key_id: ENV.fetch("APP_STORE_CONNECT_KEY_ID"),
    private_key_path: ENV.fetch("APP_STORE_CONNECT_PRIVATE_KEY_PATH")
  )
  project = JSON.parse(File.read("Project.json"))
  signing = TestFlightSigning.new(
    client: client,
    fingerprint: ENV.fetch("DISTRIBUTION_CERTIFICATE_SHA1"),
    team_id: ENV.fetch("APPLE_TEAM_ID")
  )
  export = signing.prepare(
    project,
    profiles_directory: File.expand_path("~/Library/Developer/Xcode/UserData/Provisioning Profiles"),
    release_entitlements: release_entitlements
  )
  File.write(project_path, JSON.generate(project))
  File.write(export_path, JSON.generate(export))
end
