# frozen_string_literal: true
# 우아공원: 공원 종류·시설 × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # 분류 => [slug, 표시명, 판별 람다(row, 시설문자열)]
  KINDS = {
    '어린이' => ['children', '어린이공원', ->(r, _) { r['parkType'] == '어린이공원' }],
    '근린' => ['neighborhood', '근린공원', ->(r, _) { r['parkType'] == '근린공원' }],
    '소공원' => ['small', '소공원', ->(r, _) { r['parkType'] == '소공원' }],
    '수변' => ['waterside', '수변공원', ->(r, _) { r['parkType'] == '수변공원' }],
    '문화' => ['culture', '문화공원', ->(r, _) { r['parkType'] == '문화공원' }],
    '체육' => ['sports', '체육공원', ->(r, _) { r['parkType'] == '체육공원' }],
    '역사' => ['history', '역사공원', ->(r, _) { r['parkType'] == '역사공원' }],
    '농구장' => ['basketball', '농구장 있는 공원', ->(_, f) { f.include?('농구') }],
    '배드민턴' => ['badminton', '배드민턴장 있는 공원', ->(_, f) { f.include?('배드민턴') }],
    '풋살' => ['futsal', '풋살장·축구장 있는 공원', ->(_, f) { f =~ /풋살|축구/ }],
    '화장실' => ['toilet', '화장실 있는 공원', ->(_, f) { f.include?('화장실') }],
    '놀이터' => ['playground', '놀이터 있는 공원', ->(_, f) { f =~ /놀이대|놀이터|그네|미끄럼/ }],
    '주차' => ['parking', '주차장 있는 공원', ->(_, f) { f.include?('주차') }]
  }.freeze

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      path = File.join(site.source, '_data_src/parks.json')
      return unless File.exist?(path)

      lots = (1..3).reduce({}) { |h, n| h.merge(WooaCat.lot_index(site.source, "_rawdata/page#{n}.json")) }
      rows = JSON.parse(File.read(path, encoding: 'utf-8')).reject { |r| r['slug'].to_s.empty? }
      items = rows.map do |r|
        facility = %w[sportFacility playFacility convFacility cultureFacility etcFacility].flat_map { |k| Array(r[k]) }
                                                                                       .map { |f| f.to_s.strip }.reject(&:empty?).uniq
        area = r['area'].to_f
        extra = []
        extra << "면적 #{WooaHub.comma(area.round)}㎡" if area.positive?
        extra << facility.first(6).join(', ') unless facility.empty?
        { name: r['parkName'], url: "/park/#{r['slug']}/",
          cats: KINDS.filter_map { |k, (_, _, test)| k if test.call(r, facility.join('+')) },
          sido: r['doShort'].to_s, city: r['sigungu'].to_s,
          dong: WooaCat.jibun_dong(lots[[r['lat'].to_s, r['lng'].to_s]], r['addr']), addr: r['addr'], phone: r['tel'].to_s,
          sub: r['parkType'].to_s, extra: extra.join(' · '), area: area, facility: facility }
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        case page.data['layout']
        when 'region'
          sido = page.data['do_name'] || page.data['doShort']
          page.data['catLinks'] = builder.links_for(sido) if sido
        when 'hub_sg'
          page.data['catLinks'] = builder.links_for(page.data['doShort'], page.data['sigungu'])
        when 'hub_dong'
          page.data['catLinks'] = builder.links_for(page.data['doShort'], page.data['sigungu'], page.data['dong'])
        end
      end
      Jekyll.logger.info 'CatGenerator:', "공원 종류×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: KINDS.to_h { |c, v| [c, v[0]] },
        labels: KINDS.to_h { |c, v| [c, v[1]] },
        title_tail: '위치·시설',
        index_title: '종류·시설별 공원 찾기',
        index_lead: '어린이공원, 근린공원처럼 종류를 고르거나 농구장·배드민턴장·화장실 같은 시설로 지역 공원을 찾을 수 있습니다.',
        source: '전국도시공원정보표준데이터 기준입니다. 시설은 등록 정보이며 실제 운영 상태는 다를 수 있습니다.',
        stats: method(:stats),
        faq: [
          ['공원 시설 정보는 정확한가요?', '지방자치단체가 등록한 정보입니다. 시설이 바뀌었을 수 있으니 필요하면 관리 부서에 확인하세요.']
        ]
      }
    end

    def stats(list, _kind)
      lines = []
      big = list.max_by { |i| i[:area] }
      lines << "가장 넓은 곳: #{big[:name]} (#{WooaHub.comma(big[:area].round)}㎡)" if big && big[:area].positive?
      total = list.sum { |i| i[:area] }
      lines << "면적 합계: 약 #{WooaHub.comma(total.round)}㎡" if total.positive? && list.size > 1
      fac = WooaHub.tally(list.flat_map { |i| i[:facility] }).first(6)
      lines << "많이 갖춘 시설: #{fac.map { |f, n| "#{f} #{WooaHub.comma(n)}곳" }.join(', ')}" unless fac.empty?
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
