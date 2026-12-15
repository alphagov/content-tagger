RSpec.describe ApplicationHelper, type: :helper do
  describe "#safe_href" do
    it "allows valid http and https URLs" do
      expect(helper.safe_href("https://example.com")).to eq("https://example.com")
      expect(helper.safe_href("http://example.com")).to eq("http://example.com")
    end

    it "trims leading and trailing whitespace" do
      expect(helper.safe_href("  https://example.com  ")).to eq("https://example.com")
    end

    it "blocks malicious javascript links" do
      expect(helper.safe_href("javascript:alert('XSS')")).to eq("#")
      expect(helper.safe_href("JAVASCRIPT:alert(1)")).to eq("#")
    end

    it "blocks unexpected protocols like data or ftp" do
      expect(helper.safe_href("data:text/html,payload")).to eq("#")
      expect(helper.safe_href("ftp://files.com")).to eq("#")
    end

    it "handles nil and empty values gracefully" do
      expect(helper.safe_href(nil)).to eq("#")
      expect(helper.safe_href("")).to eq("#")
    end

    it "handles completely malformed strings safely" do
      expect(helper.safe_href("just text")).to eq("#")
      expect(helper.safe_href("http://:invalid")).to eq("#")
    end
  end

  describe "#service_navigation_items" do
    before do
      without_partial_double_verification do
        allow(helper).to receive_messages(user_can_administer_taxonomy?: can_administer, user_can_access_tagathon_tools?: can_use_tagathon, active_navigation_item: "taxons")
      end
    end

    context "with all permissions" do
      let(:can_administer) { true }
      let(:can_use_tagathon) { true }

      it "returns every item, marking only the current section active" do
        items = helper.service_navigation_items
        expect(items.map { |i| i[:text] }).to eq(["Edit a page", "Bulk tag", "Edit taxonomy", "Tagging history", "Taxonomy Health", "Projects"])
        expect(items.select { |i| i[:active] }.map { |i| i[:text] }).to eq(["Edit taxonomy"])
      end
    end

    context "with only tagathon access" do
      let(:can_administer) { false }
      let(:can_use_tagathon) { true }

      it "only returns Projects" do
        expect(helper.service_navigation_items.map { |i| i[:text] }).to eq(%w[Projects])
      end
    end

    context "with no permissions" do
      let(:can_administer) { false }
      let(:can_use_tagathon) { false }

      it "returns no items" do
        expect(helper.service_navigation_items).to be_empty
      end
    end
  end
end
