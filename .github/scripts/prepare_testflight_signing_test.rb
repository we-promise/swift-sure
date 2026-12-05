# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "prepare_testflight_signing"

class TestFlightSigningTest < Minitest::Test
  CERTIFICATE = "fixture certificate data"
  FINGERPRINT = OpenSSL::Digest::SHA1.hexdigest(CERTIFICATE).upcase
  TEAM = "TESTTEAM01"

  def test_installs_profiles_and_uses_the_same_certificate_for_archive_and_export
    api = FakeApple.new
    project = load_project
    Dir.mktmpdir do |profiles|
      export = signing(api).prepare(project, profiles_directory: profiles, release_entitlements: "/tmp/release.entitlements")

      assert_equal ["am.sure.insights.watchkitapp", "am.sure.insights.financekit-background"], api.created_bundles
      assert_equal "manual", export.fetch("signingStyle")
      assert_equal FINGERPRINT, export.fetch("signingCertificate")
      assert_equal "/tmp/release.entitlements", project.dig("targets", "Sure", "settings", "base", "CODE_SIGN_ENTITLEMENTS[sdk=iphoneos*]")
      TestFlightSigning::TARGETS.each do |target|
        settings = project.fetch("targets").fetch(target).fetch("settings")
        bundle = settings.fetch("base").fetch("PRODUCT_BUNDLE_IDENTIFIER")
        release = settings.fetch("configs").fetch("Release")
        uuid = export.fetch("provisioningProfiles").fetch(bundle)

        assert_equal "Manual", release.fetch("CODE_SIGN_STYLE")
        assert_equal TEAM, release.fetch("DEVELOPMENT_TEAM")
        assert_equal FINGERPRINT, release.fetch("CODE_SIGN_IDENTITY")
        assert_equal uuid, release.fetch("PROVISIONING_PROFILE_SPECIFIER")
        assert_equal "signed profile fixture", File.binread(File.join(profiles, "#{uuid}.mobileprovision"))
      end
    end
  end

  def test_stops_before_provisioning_if_the_imported_certificate_is_unknown
    api = FakeApple.new
    Dir.mktmpdir do |profiles|
      error = assert_raises(RuntimeError) do
        signing(api, fingerprint: "0" * 40).prepare(load_project, profiles_directory: profiles, release_entitlements: "/tmp/release.entitlements")
      end
      assert_match(/imported distribution certificate/, error.message)
      assert_empty api.created_bundles
    end
  end

  private

  def load_project
    JSON.parse(File.read(File.expand_path("../../Project.json", __dir__)))
  end

  def signing(api, fingerprint: FINGERPRINT)
    TestFlightSigning.new(client: api, fingerprint: fingerprint, team_id: TEAM, now: Time.utc(2026, 12, 5))
  end

  class FakeApple
    attr_reader :created_bundles

    def initialize
      @created_bundles = []
    end

    def get_all(path, _query)
      case path
      when "/v1/certificates"
        [{ "id" => "fixture-cert", "attributes" => { "certificateContent" => Base64.strict_encode64(CERTIFICATE) } }]
      when "/v1/profiles"
        [
          profile("1", "am.sure.insights", "fixture-cert", "2027-01-01T00:00:00Z"),
          profile("2", "am.sure.insights.watchkitapp", "other-cert", "2027-01-01T00:00:00Z"),
          profile("3", "am.sure.insights.financekit-background", "fixture-cert", "2025-01-01T00:00:00Z")
        ]
      else
        raise "Unexpected Apple endpoint #{path}"
      end
    end

    def get(path, query)
      if path == "/v1/bundleIds"
        bundle = query.fetch("filter[identifier]")
        return { "data" => [{ "id" => bundle, "attributes" => { "identifier" => bundle } }] }
      end

      profile_id = path.delete_prefix("/v1/profiles/")
      { "data" => { "attributes" => {
        "uuid" => "00000000-0000-0000-0000-#{profile_id.rjust(12, '0')}",
        "profileContent" => Base64.strict_encode64("signed profile fixture")
      } } }
    end

    def post(path, request)
      raise "Unexpected Apple endpoint #{path}" unless path == "/v1/profiles"
      data = request.fetch(:data)
      raise "Wrong profile type" unless data.dig(:attributes, :profileType) == "IOS_APP_STORE"
      relationships = data.fetch(:relationships)
      raise "Wrong certificate" unless relationships.dig(:certificates, :data, 0, :id) == "fixture-cert"

      @created_bundles << relationships.dig(:bundleId, :data, :id)
      { "data" => { "id" => (3 + @created_bundles.length).to_s } }
    end

    def profile(id, bundle, certificate, expiration)
      {
        "id" => id,
        "attributes" => { "expirationDate" => expiration },
        "relationships" => {
          "bundleId" => { "data" => { "id" => bundle } },
          "certificates" => { "data" => [{ "id" => certificate }] }
        }
      }
    end
  end
end
