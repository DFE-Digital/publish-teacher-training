# frozen_string_literal: true

require "rails_helper"

RSpec.describe Courses::Query do # rubocop:disable RSpec/SpecFilePathFormat
  subject(:results) { described_class.call(params:) }

  context "when searching by provider" do
    let!(:warwick_provider) do
      create(:provider, provider_name: "Warwick University")
    end
    let!(:warwick_courses) do
      [
        create(:course, :with_full_time_sites, :published, provider: warwick_provider, name: "Biology"),
        create(:course, :with_full_time_sites, :published, provider: warwick_provider, name: "Computing"),
      ]
    end
    let!(:niot_provider) do
      create(:provider, provider_name: "NIoT")
    end
    let!(:niot_accredited_courses) do
      [
        create(:course, :with_full_time_sites, :published, accredited_provider_code: niot_provider.provider_code, name: "Biology"),
        create(:course, :with_full_time_sites, :published, accredited_provider_code: niot_provider.provider_code, name: "Computing"),
      ]
    end
    let!(:essex_provider) do
      create(:provider, provider_name: "Essex University")
    end
    let!(:essex_courses) do
      [
        create(:course, :with_full_time_sites, :published, provider: essex_provider, name: "Biology"),
        create(:course, :with_full_time_sites, :published, provider: essex_provider, name: "Computing"),
      ]
    end

    context "when searching by provider name for the self ratified provider" do
      let(:params) { { provider_name: "Essex University" } }

      it "returns offered courses by the provider" do
        expect(results).to match_collection(
          essex_courses,
          attribute_names: %w[id name provider_name],
        )
      end
    end

    context "when searching by provider code for the self ratified provider" do
      let(:params) { { provider_code: essex_provider.provider_code } }

      it "returns offered courses by the provider" do
        expect(results).to match_collection(
          essex_courses,
          attribute_names: %w[id name provider_name],
        )
      end
    end

    context "when searching by provider name for the accredited provider" do
      let(:params) { { provider_name: "NIoT" } }

      it "returns offered courses by the provider" do
        expect(results).to match_collection(
          niot_accredited_courses,
          attribute_names: %w[id name provider_name],
        )
      end
    end

    context "when searching by provider code for the accredited provider" do
      let(:params) { { provider_code: niot_provider.provider_code } }

      it "returns offered courses by the provider" do
        expect(results).to match_collection(
          niot_accredited_courses,
          attribute_names: %w[id name provider_name],
        )
      end
    end

    context "when no results when searching by provider name" do
      let(:params) { { provider_name: "University that does not exist" } }

      it "returns no courses" do
        expect(results).to match_collection(
          [],
          attribute_names: %w[id name provider_name],
        )
      end
    end

    context "when provider code from another cycle" do
      let!(:last_cycle) { create(:recruitment_cycle, :previous) }
      let!(:last_cycle_niot) do
        create(
          :provider,
          provider_code: niot_provider.provider_code,
          recruitment_cycle: last_cycle,
        )
      end
      let!(:last_cycle_niot_accredited_courses) do
        create_list(:course, 2, :with_full_time_sites, :published, accredited_provider_code: last_cycle_niot.provider_code, provider: create(:provider, recruitment_cycle: last_cycle))
      end
      let!(:last_cycle_essex_provider) do
        create(:provider, provider_code: essex_provider.provider_code, recruitment_cycle: last_cycle)
      end
      let!(:last_cycle_essex_courses) do
        create_list(:course, 2, :with_full_time_sites, :published, provider: last_cycle_essex_provider)
      end

      it "returns only accredited courses from current cycle" do
        expect(
          described_class.call(
            params: { provider_code: last_cycle_niot.provider_code },
          ),
        ).to match_collection(
          niot_accredited_courses,
          attribute_names: %w[id name provider_name recruitment_cycle],
        )
      end

      it "returns only courses from current cycle" do
        expect(
          described_class.call(
            params: { provider_code: last_cycle_essex_provider.provider_code },
          ),
        ).to match_collection(
          essex_courses,
          attribute_names: %w[id name provider_name recruitment_cycle],
        )
      end
    end
  end

  context "when searching excluding courses" do
    let(:provider) { create(:provider) }
    let(:course_code) { "EX12" }
    let(:params) { { excluded_courses: { provider_code: provider.provider_code, course_code: } } }

    it "excludes specified courses from the results" do
      create(:course, :with_full_time_sites, :published,
             name: "Excluded Course",
             course_code:,
             provider:)

      included_course_provider = create(:provider)
      included_course = create(:course, :with_full_time_sites, :published,
                               name: "Included Course",
                               provider: included_course_provider)

      different_provider = create(:provider)
      same_course_code_different_provider_course = create(:course, :with_full_time_sites, :published,
                                                          name: "Included Course with same course code but different provider",
                                                          course_code:,
                                                          provider: different_provider)

      expect(results).to match_collection(
        [included_course, same_course_code_different_provider_course],
        attribute_names: %w[name],
      )
    end
  end

  context "when searching excluding courses array" do
    let(:excluded_provider) { create(:provider) }
    let(:included_course_provider) { create(:provider) }
    let(:course_code) { "EX12" }
    let(:params) { { excluded_courses: [{ provider_code: excluded_provider.provider_code, course_code: }] } }

    it "excludes specified courses from the results" do
      create(:course, :with_full_time_sites, :published,
             name: "Excluded Course",
             course_code:,
             provider: excluded_provider)

      included_course = create(:course, :with_full_time_sites, :published,
                               name: "Included Course",
                               provider: included_course_provider)

      same_course_code_different_provider = create(:course, :with_full_time_sites, :published,
                                                   name: "Included Course with same course code but different provider",
                                                   course_code:,
                                                   provider: create(:provider))

      expect(results).to match_collection(
        [included_course, same_course_code_different_provider],
        attribute_names: %w[name],
      )
    end
  end

  describe "#provider_subjects_with_multiple_accredited_providers" do
    subject(:pairs) do
      query = described_class.new(params:)
      query.call
      query.provider_subjects_with_multiple_accredited_providers
    end

    let(:biology) { find_or_create(:secondary_subject, :biology) }
    let(:physics) { find_or_create(:secondary_subject, :physics) }
    let(:mmu) { create(:provider, :accredited_provider, provider_name: "Manchester Metropolitan University") }
    let(:edge_hill) { create(:provider, :accredited_provider, provider_name: "Edge Hill University") }
    let(:oakwood) { create(:provider, provider_name: "Oakwood Academy") }

    context "when the training partner offers the same subject with different accredited providers" do
      let(:params) { { provider_name: "Oakwood Academy" } }

      before do
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: edge_hill.provider_code, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code, subjects: [physics], master_subject_id: physics.id)
      end

      it "returns the provider and subject pair" do
        expect(pairs).to eq(Set[[oakwood.id, biology.id]])
      end
    end

    # The method builds on the scope after every filter and ordering has been
    # applied, and those add joins, selects and GROUP BYs of their own.
    context "when combined with other filters and orderings" do
      let(:london) { build(:location, :london) }

      before do
        [mmu, edge_hill].each do |accredited_provider|
          course = create(
            :course, :secondary, :published, :fee,
            provider: oakwood,
            accredited_provider_code: accredited_provider.provider_code,
            subjects: [biology],
            master_subject_id: biology.id,
            fee_uk_eu: 9000,
            fee_international: 18_000,
            enrichments: [build(:course_enrichment, :published)]
          )
          create(:site_status, :findable, course:)
          create(:course_school, course:, gias_school: create(:gias_school, latitude: london.latitude, longitude: london.longitude))
        end
      end

      {
        "a subject filter" => -> { { subjects: [biology.subject_code] } },
        "a location filter" => -> { { latitude: london.latitude, longitude: london.longitude, radius: 10 } },
        "UK fee ordering" => -> { { order: "fee_uk_ascending" } },
        "international fee ordering" => -> { { order: "fee_intl_ascending" } },
        "newest course ordering" => -> { { order: "newest_course" } },
        "a location filter and UK fee ordering" => -> { { latitude: london.latitude, longitude: london.longitude, radius: 10, order: "fee_uk_ascending" } },
        "a subject filter, a location filter and international fee ordering" => -> { { subjects: [biology.subject_code], latitude: london.latitude, longitude: london.longitude, radius: 10, order: "fee_intl_ascending" } },
      }.each do |description, extra_params|
        context "with #{description}" do
          let(:params) { { provider_name: "Oakwood Academy" }.merge(instance_exec(&extra_params)) }

          it "returns the provider and subject pair" do
            expect(pairs).to eq(Set[[oakwood.id, biology.id]])
          end
        end
      end

      context "with a subject filter for a different subject" do
        let(:params) { { provider_name: "Oakwood Academy", subjects: [physics.subject_code] } }

        it "returns nothing" do
          expect(pairs).to be_empty
        end
      end
    end

    context "when the training partner offers different subjects with different accredited providers" do
      let(:params) { { provider_name: "Oakwood Academy" } }

      before do
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: edge_hill.provider_code, subjects: [physics], master_subject_id: physics.id)
      end

      it "returns nothing" do
        expect(pairs).to be_empty
      end
    end

    context "when searching by the accredited provider" do
      let(:params) { { provider_name: "Manchester Metropolitan University" } }

      before do
        create(:course, :secondary, :with_full_time_sites, :published, provider: mmu, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: edge_hill.provider_code, subjects: [biology], master_subject_id: biology.id)
      end

      it "returns nothing because each training partner only has that accredited provider in the results" do
        expect(pairs).to be_empty
      end
    end

    context "when not searching by provider" do
      let(:params) { {} }

      before do
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code, subjects: [biology], master_subject_id: biology.id)
        create(:course, :secondary, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: edge_hill.provider_code, subjects: [biology], master_subject_id: biology.id)
      end

      it "returns nothing" do
        expect(pairs).to be_empty
      end
    end
  end

  describe "#accredited_provider_names" do
    subject(:names) do
      query = described_class.new(params:)
      query.call
      query.accredited_provider_names
    end

    let(:mmu) { create(:provider, :accredited_provider, provider_name: "Manchester Metropolitan University") }
    let(:edge_hill) { create(:provider, :accredited_provider, provider_name: "Edge Hill University") }
    let(:oakwood) { create(:provider, provider_name: "Oakwood Academy") }

    before do
      create(:course, :with_full_time_sites, :published, provider: mmu)
      create(:course, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: mmu.provider_code)
      create(:course, :with_full_time_sites, :published, provider: oakwood, accredited_provider_code: edge_hill.provider_code)
      create(:course, :with_full_time_sites, :published, accredited_provider_code: edge_hill.provider_code)
    end

    context "when searching by provider" do
      let(:params) { { provider_name: "Oakwood Academy" } }

      it "returns the names of the accredited providers in the results, keyed by provider code" do
        expect(names).to eq(
          mmu.provider_code => "Manchester Metropolitan University",
          edge_hill.provider_code => "Edge Hill University",
        )
      end

      it "loads them in a single query" do
        query = described_class.new(params:)
        query.call

        expect(count_queries { query.accredited_provider_names }).to eq(1)
      end
    end

    context "when searching by provider and ordering by fee" do
      let(:params) { { provider_name: "Oakwood Academy", order: "fee_uk_ascending" } }

      it "returns the names of the accredited providers in the results" do
        expect(names.keys).to contain_exactly(mmu.provider_code, edge_hill.provider_code)
      end
    end

    context "when not searching by provider" do
      let(:params) { {} }

      it "returns nothing" do
        expect(names).to eq({})
      end
    end

    context "when not searching by provider, given a page of courses" do
      let(:params) { {} }

      it "returns the names of those courses' accredited providers" do
        query = described_class.new(params:)
        courses = query.call.select { |course| course.provider == oakwood && course.accredited_provider_code == mmu.provider_code }

        expect(query.accredited_provider_names(courses)).to eq(mmu.provider_code => "Manchester Metropolitan University")
      end
    end

    context "when searching by provider, given a page of courses" do
      let(:params) { { provider_name: "Oakwood Academy" } }

      it "returns the names of the accredited providers in all the results" do
        query = described_class.new(params:)
        courses = query.call.first(1)

        expect(query.accredited_provider_names(courses).keys).to contain_exactly(mmu.provider_code, edge_hill.provider_code)
      end
    end
  end
end
