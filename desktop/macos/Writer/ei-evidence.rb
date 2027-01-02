# Evidence Inference v2 test articles, commit a661e8c14f973398380c8865cf2f27a535aaaf6d.
# Keep physician spans, outcomes and decisions out of the Swift runner.
require 'csv'
require 'digest'
require 'json'
Dir.chdir(File.join(__dir__, 'evaluation'))

def sha(text)
  Digest::SHA256.hexdigest(text)
end

def checked(file, expected)
  text = File.read('ei-' + file)
  abort "Bad input: #{file}" unless sha(text) == expected
  text
end

split = checked('ev2_test_article_ids.txt', '3010f0df3b322fe9d8b4bbc2b9c11a57e1f3586f70b06a5402255e62c310ba9e').lines.map(&:strip)
blind = ENV['PAPER_SET']=='ei-blind'
binding = ENV['PAPER_SET']=='ei-binding'
links = ENV['PAPER_SET']=='ei-links'
validation = ENV['PAPER_SET']=='ei-sections'
measurement = ENV['PAPER_SET']=='ei-measure'
followup = ENV['PAPER_SET']=='ei-followup'
cohort = ENV['PAPER_SET']=='ei-cohort'
transfer = ENV['PAPER_SET']=='ei-records' || cohort
reconstruction = ENV['PAPER_SET']=='ei-structure' || transfer
screening = ENV['PAPER_SET']=='ei-screen' || reconstruction
visits = ENV['PAPER_SET']=='ei-visits' || followup || screening
prefix = ENV.fetch('PAPER_SET','ei')
samples = %w[ei ei-blind ei-binding ei-links ei-sections ei-measure ei-visits ei-followup ei-screen ei-structure ei-records ei-cohort ei-prospective ei-attribution ei-collective ei-scope ei-entities ei-contrasts ei-routes ei-endpoints ei-phase]
phase_sample = prefix == 'ei-phase'
endpoint_sample = prefix == 'ei-endpoints'
route_sample = prefix == 'ei-routes'
contrast_sample = prefix == 'ei-contrasts'
entity_sample = prefix == 'ei-entities'
scope_sample = prefix == 'ei-scope'
targeted = prefix == 'ei-collective' || scope_sample || entity_sample || contrast_sample || route_sample || endpoint_sample || phase_sample
attribution = prefix == 'ei-attribution'
prospective = prefix == 'ei-prospective' || attribution || targeted
abort 'Unknown sample' unless samples.include?(prefix)
earlier_inputs=samples.take_while { |sample| sample!=prefix }.map { |sample| sample+'-papers.json' }
if route_sample || endpoint_sample || phase_sample
  split |= checked('ev1_test_article_ids.txt','1a9c5c66957504017d5128e2af00fc663e45aba57fdf253cda5d126b5de24e55').lines.map(&:strip)
  split |= checked('ev1_validation_article_ids.txt','89d372035b3f5a4403ba58cb1c9d43665c56d43f3de93c3a0da664f243d535ca').lines.map(&:strip)
  split |= checked('ev2_validation_article_ids.txt','279515bba82bb861c8dacabf43a3a59d6fbd88e7d33bd8f4b450c538f8ce5023').lines.map(&:strip)
elsif measurement || visits
  split = checked('ev1_validation_article_ids.txt','89d372035b3f5a4403ba58cb1c9d43665c56d43f3de93c3a0da664f243d535ca').lines.map(&:strip) -
    split - checked('ev1_test_article_ids.txt','1a9c5c66957504017d5128e2af00fc663e45aba57fdf253cda5d126b5de24e55').lines.map(&:strip) -
    checked('ev2_validation_article_ids.txt','279515bba82bb861c8dacabf43a3a59d6fbd88e7d33bd8f4b450c538f8ce5023').lines.map(&:strip)
elsif validation
  split = checked('ev2_validation_article_ids.txt','279515bba82bb861c8dacabf43a3a59d6fbd88e7d33bd8f4b450c538f8ce5023').lines.map(&:strip) -
    split - checked('ev1_test_article_ids.txt','1a9c5c66957504017d5128e2af00fc663e45aba57fdf253cda5d126b5de24e55').lines.map(&:strip)
elsif blind || binding || links || targeted
  split = checked('ev1_test_article_ids.txt', '1a9c5c66957504017d5128e2af00fc663e45aba57fdf253cda5d126b5de24e55').lines.map(&:strip)-split
end
votes = CSV.parse(checked('annotations_merged.csv', 'a5dd1a3583e5105a0f77d3e1c695008879859425c9a93dfbc07054ef462e0255'), headers: true)
prompts = CSV.parse(checked('prompts_merged.csv', '0d70d9e1e78d113fdbbd4919310eab7768d6a328368f7d8f9d5a3b48f99c25d3'), headers: true).group_by { |p| p['PromptID'] }
valid = votes.select do |v|
  split.include?(v['PMCID']) && v['Valid Label'] == 'True' && v['Valid Reasoning'] == 'True'
end
def potential(v)
  text = v['Annotations'].to_s
  text.size >= 110 && text.match?(/[.!?] +[A-Z][a-z]/)
end
eligible=valid.select { |v| potential(v) }
selected = eligible.map { |v| v['PMCID'] }.uniq
if phase_sample
  # Unfetched papers in SHA256("phase48:<stratum>:<PMCID>") order.
  # Sampling vocabulary is not a label for the scope of an effect.
  phase=valid.select { |v| v['Annotations'].to_s.match?(/\b(?:follow[- ]?up|cross[- ]?over|period|phase|extension|after|during|post[- ]?(?:study|test|treatment|intervention))\b/i) }
  groups=valid.select { |v| v['Annotations'].to_s.match?(/\b(?:subgroups?|older|younger|elderly|women|men|males?|females?|aged|stratified|patients with|subjects with|those with)\b/i) }
  change=valid.select { |v| v['Annotations'].to_s.match?(/\b(?:baseline|within|between|changes?|increased?|decreased?|compared|versus|vs)\b/i) }
  ids = [
    %w[5976302 1915612 5827032 5490100 2852703 5982050],
    %w[3718630 3718707 4218766 3664320],
    %w[5827476 5769191 3707768 1619408 3664406 116601 3021887 1334191],
    %w[5801518 5725301 1931598 5564101 115849 4681166],
  ]
  selected = ids.flatten
  abort 'Invalid phase sample' unless selected.size==24 && selected.uniq==selected && (selected - split).empty?
  strata_by_id = {}
  eligible = [phase,groups,change,valid].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[phase subgroup change remaining][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif endpoint_sample
  # Previously unfetched articles ordered by SHA256("endpoint47:<stratum>:<PMCID>").
  # Sampling proxies only. No outcomes or study IDs used in the verifier.
  tests=valid.select { |v| v['Annotations'].to_s.scan(/\bp\s*[=<≥≤>]/i).size>=2 }
  multi=valid.select { |v| prompts.fetch(v['PromptID']).first['Outcome'].to_s.match?(/\b(?:and|or)\b|,|&/i) }
  names=valid.select { |v| prompts.fetch(v['PromptID']).first.values_at('Intervention','Comparator').join(" ").match?(/[A-Z]{2,}|\b[A-Z][a-z]{2,}\b/) }
  ids = [
    %w[5966460 3701988 5976949 1693922 3494227 1713262 5030453],
    %w[1978057 2869037 3635594 5732479 2699722 1891198 3622234 1940068],
    %w[5799988 2474855 4177066 5777927 5807541 3751573 3493721 3630066],
  ]
  selected = ids.flatten
  abort 'Invalid endpoint sample' unless selected.size==23 && selected.uniq==selected && (selected - split).empty?
  strata_by_id = {}
  eligible = [tests,multi,names].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[tests compound names][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif route_sample
  # Remaining unfetched validation/test papers in SHA256("route46:<stratum>:<PMCID>") order.
  # Route vocabulary does not establish that routes are the randomized arms.
  routes=valid.select do |v|
    p=prompts.fetch(v['PromptID']).first
    (p.values_at('Intervention','Comparator')+[v['Annotations']]).compact.join(' ').match?(/\b(?:oral(?:ly)?|topical(?:ly)?|intravenous(?:ly)?|intramuscular(?:ly)?|epidural|inhaled|inhalation|subcutaneous(?:ly)?|transdermal|intranasal|infusion|intrathecal|injection|IV|i\.v\.)\b/i)
  end
  tests=valid.select { |v| v['Annotations'].to_s.scan(/\bp\s*[=<≥≤>]/i).size>=2 }
  names=valid.select do |v|
    prompts.fetch(v['PromptID']).first.values_at('Intervention','Comparator','Outcome').compact.any? { |s| s.match?(/\b[A-Z][a-z]{2,}\b/) }
  end
  ids = [
    %w[5815237 5735483 5707229 5569261],
    %w[1783656 5840469 4175229 3766084 5819581 32174 4162719 1087200 3668608 5426756],
    %w[5866733 1569640 5845721 3622018 3744465 4221328 2529259 5313491 3636850 5800236],
  ]
  selected = ids.flatten
  abort 'Invalid route sample' unless selected.size==24 && selected.uniq==selected && (selected - split).empty?
  strata_by_id = {}
  eligible = [routes,tests,names].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[routes multiple names][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif contrast_sample
  # Unfetched ev1-only test papers by SHA256("contrast45:<stratum>:<PMCID>").
  # Exclude the known empty source. Capitalization and number count are
  # sampling proxies, not evidence that a pair or measurement is valid.
  aliases = valid.select do |v|
    p = prompts.fetch(v['PromptID']).first
    (p.values_at('Intervention','Comparator')+[v['Annotations']]).compact.any? { |s| s.match?(/\b[A-Z]{2,}[\dA-Za-z-]*\b|\([A-Za-z]{2,}\)/) }
  end
  multiple = valid.select do |v|
    v['Annotations'].to_s.scan(/\b\d+(?:\.\d+)?/).size>=3
  end
  ids = [
    %w[4202567 3314673 5381869 3290117 5940475 5873424 1713239 3571894],
    %w[1693558 4663612 3376511 5551190 4296355 4602159 4520847 4192987],
    %w[4868921 4276527 5771358 4334844 4118506 3034877 4893758 3406192],
  ]
  selected = ids.flatten
  abort 'Invalid contrast sample' unless selected.size==24 && selected.uniq==selected && (selected - split).empty?
  strata_by_id = {}
  eligible = [aliases,multiple,valid].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[aliases numbers remaining][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif entity_sample
  # Unfetched ev1-only test papers by SHA256("binding44:<stratum>:<PMCID>").
  entities = valid.select do |v|
    p = prompts.fetch(v['PromptID']).first
    p.values_at('Intervention','Comparator','Outcome').compact.any? { |s| s.match?(/\b[A-Z]{2,}[\dA-Za-z-]*\b|\b[\p{L}]+-\d|\([A-Za-z]{2,}\)/) }
  end
  comparisons = valid.select do |v|
    v['Annotations'].to_s.match?(/\b(?:significantly (?:higher|lower|greater)|no (?:statistically )?significant differences?|did not differ significantly|not significantly different)\b/i)
  end
  ids = [
    %w[2206488 3604641 4109867 3295238 4435250 5551214 2784386 5536158 3536709 4889193],
    %w[3400348 5409660 3526879 4872285 5525580 5620095 4092903 4830045 4145879 3651817],
    %w[4904283 5541727 4260664 2442830 5599448 3253463 5968838 3386590 3412848 3484141],
  ]
  selected = ids.flatten
  abort 'Invalid entity sample' unless selected.uniq.size==30 && (selected - split).empty?
  selected.delete('2206488') # Empty article in the pinned release.
  strata_by_id = {}
  eligible = [entities,comparisons,valid].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[entities contrasts remaining][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif scope_sample
  # Previously unfetched ev1-only test papers by SHA256("scope43:<stratum>:<PMCID>").
  # Three treatment strings for one endpoint is a screening proxy, not proof of three arms.
  by_id=valid.group_by { |v| v['PMCID'] }
  arm_tasks = by_id.values.flat_map do |rows|
    rows.group_by { |v| prompts.fetch(v['PromptID']).first['Outcome'].to_s.downcase.strip }.values.select do |pool|
      pool.flat_map { |v| prompts.fetch(v['PromptID']).first.values_at('Intervention','Comparator') }.compact.map { |s| s.strip.downcase }.uniq.size >= 3
    end.flatten(1)
  end
  population = valid.select do |v|
    [prompts.fetch(v['PromptID']).first['Outcome'],v['Annotations']].join(' ').match?(/\b(?:ITT|mITT|PP|intention[ -]to[ -]treat|intent[ -]to[ -]treat|per[ -]protocol|completers|subgroup|responders|among (?:the )?(?:men|women|patients|children)|participants with|patients with)\b/i)
  end
  endpoints = valid.select do |v|
    prompts.fetch(v['PromptID']).first['Outcome'].to_s.match?(/\b(?:and|or|combined|composite|incidence|frequency|risk|proportion|time to|percentage|rates?)\b/i)
  end
  ids = [
    %w[4140238 3199893 5332489 5934937 3585302 4076224 5236513 3798588 5456350 3159986],
    %w[5451423 5910333 4264479 4674480 5880517 3266642 3329148 4069535 2723123 2694359 3293139],
    %w[3222191 3972946 3191350 5176312 4497728 3914313 5467351 4870813 4263705 4717319 3316967],
  ]
  selected = ids.flatten
  abort 'Invalid scope sample' unless selected.uniq.size==32 && (selected - split).empty?
  strata_by_id = {}
  eligible = [population,arm_tasks,endpoints].each_with_index.flat_map do |rows,i|
    ids[i].each { |id| strata_by_id[id]=%i[population arms endpoint][i] }
    rows.select { |v| ids[i].include?(v['PMCID']) }
  end
elsif targeted
  # Unfetched ev1 test articles excluding ev2 test. First 16 by
  # SHA256("collective42:" + PMCID), then 16 disjoint visit articles
  # by SHA256("visit42:" + PMCID). No model scores or label directions.
  collective_ids = %w[3790030 5051624 4716419 2837810 4918678 5763662 3778569 4483323 4143738 3219777 5153622 3179725 3850342 4344344 3539107 4918317]
  visit_ids = %w[4600230 4094569 5846971 2755037 4096387 5835896 5656289 5516192 4990278 5047648 2858204 4598102 5695666 4450208 3162205 5702366]
  selected = collective_ids + visit_ids
  abort 'Invalid targeted sample' unless selected.uniq.size==32 && (selected - split).empty?
  collective_pattern=/\b(?:both (?:treatment |study )?(?:arms|groups)|between (?:the )?(?:two |both )?(?:treatment |study )?(?:arms|groups)|(?:the )?(?:two )?(?:arms|groups) (?:did not differ|were similar))\b/i
  visit_pattern=/\b(?:(?:week|month|day|year|visit)s?\s*\d+|\d+[\s-]*(?:weeks?|months?|days?|years?|hours?|wk|mo|hrs?))\b/i
  eligible = valid.select do |v|
    text = v['Annotations'].to_s
    (collective_ids.include?(v['PMCID']) && text.match?(collective_pattern)) ||
      (visit_ids.include?(v['PMCID']) && text.match?(visit_pattern) &&
       prompts.fetch(v['PromptID']).first['Outcome'].to_s.match?(visit_pattern))
  end
elsif prospective
  # Frozen first 26 previously unfetched valid ev2 test IDs ordered
  # by SHA256("longitudinal40:" + PMCID). No outcome-based selection.
  selected = %w[5411411 2365957 4218710 5093191 3680656 1794254 2596788 3643134 5633094 1550956 1676011 2699714 29050 5741948 3717757 3525562 4914313 4889182 1851720 4815896 3687883 4752985 3409545 5155184 5799986 3646538]
  # First 25 of the remaining 35 previously unfetched valid ev2 IDs
  # ordered by SHA256("attribution41:" + PMCID), before inference.
  selected = %w[5984413 29022 5818014 1705528 4712164 1914252 3718642 1852556 4771973 5878866 4210946 5809703 2667135 5777645 4733100 4745915 1810515 3757635 3494213 1382202 1968524 1065065 5816528 3556286 2699720] if attribution
  abort 'Invalid held split' unless (selected - split).empty?
  eligible=valid
elsif measurement || visits
  reserved=selected.sort_by { |id| sha('measure29:'+id) }.first(40)
  selected=reserved
  if visits
    # Select by the question only. This stratum allows single-sentence
    # references and never overlaps the first 40 reserved article IDs.
    eligible=valid.reject { |v| reserved.include?(v['PMCID']) }.select do |v|
      prompts.fetch(v['PromptID']).first['Outcome'].to_s.match?(/(?:\b(?:days?|weeks?|wks?|months?|years?|hours?|hrs?|mins?|minutes?|seconds?|baseline|follow[ -]?up)\b|\d\s*(?:h|d|wk|wks|min|ms)\b|\bmm\s*hg\b|%|\b(?:[munp]?g|[mu]?mol)\s*\/\s*[munpd]?l\b)/i)
    end
    ordered=eligible.map { |v| v['PMCID'] }.uniq.sort_by { |id| sha('visit29:'+id) }
    selected=followup ? ordered.drop(34).first(24) : ordered.first(34)
    if screening
      eligible=valid
      remaining=valid.map { |v| v['PMCID'] }.uniq-reserved-ordered.first(58)
      ordered=remaining.sort_by { |id| sha('screen31:'+id) }
      selected=reconstruction ? ordered.drop(40).first(40) : ordered.first(40)
      selected=ordered.drop(80).first(36) if transfer
      selected=ordered.drop(116) if cohort
    end
  end
elsif validation
  selected = selected.sort_by { |id| sha('section28:'+id) }.first(36)
elsif blind || binding || links
  ordered = selected.sort_by { |id| sha('holdout25:'+id) }
  selected = links ? ordered.drop(78) : binding ? ordered.drop(36).first(42) : ordered.first(36)
  selected.delete('2206488') if links # Zero-byte article in the pinned release.
end
if ARGV.first == '--files'
  puts selected.map { |id| "PMC#{id}.txt" }.sort
  exit
end
def normalize(text)
  text.downcase.gsub(/[^\p{L}\p{N}]/, '')
end
prior = {}
Dir.glob('*papers.json').each do |file|
  next if file.start_with?('ctro-')
  next if file.start_with?('ei-') && !earlier_inputs.include?(file)
  rows = JSON.parse(File.read(file))
  next unless rows.is_a?(Array)
  rows.each do |r|
    next unless r.is_a?(Hash) && r['paragraphs'].is_a?(Array)
    prior[normalize(r['question'].to_s)] = true
    r['paragraphs'].each do |p|
      key = normalize(p)
      prior[key[0,120]] = true if key.size >= 120
    end
  end
end
by_prompt = valid.group_by { |v| v['PromptID'] }
papers, gold = [], {}
eligible.group_by { |v| v['PMCID'] }.sort.each do |id, rows|
  next unless selected.include?(id)
  raise unless id.match?(/^\d+$/)
  text = File.read("ei-PMC#{id}.txt")
  lines = text.lines.map(&:strip).reject(&:empty?)
  next if lines.any? { |line| key=normalize(line); key.size>=120 && prior[key[0,120]] }
  rows.sort_by { |v| sha("m7:#{v['PromptID']}:#{v['Evidence Start']}") }.each do |v|
    span = v['Annotations'].strip
    next if (prospective || visits) && span.split.size<4
    next unless prospective || visits || span.split(/(?<=[.!?]) +(?=[A-Z][a-z])/).count { |s| s.split.size >= 4 } >= 2
    next unless text.index(span) == v['Evidence Start'].to_i && text.index(span) == text.rindex(span)
    next unless by_prompt[v['PromptID']].map { |a| a['Label Code'] }.uniq.size == 1
    prompt = prompts.fetch(v['PromptID']).find { |p| p['PMCID'] == id }
    next unless prompt
    intervention, outcome, comparator = prompt.values_at('Intervention', 'Outcome', 'Comparator')
    next if [intervention,outcome,comparator].any? { |s| s.to_s.empty? }
    q = "Did #{intervention} affect #{outcome} compared with #{comparator}?"
    next if prior[normalize(q)]
    page = lines.index { |s| s.include?(span) }
    next unless page
    papers << {id:id,question:q,paragraphs:lines}
    gold[id] = {page:page,span:span,decision:v['Label Code'],prompt:v['PromptID']}
    break
  end
end
data = JSON.generate(papers)
if binding || links || validation || measurement || visits || prospective
  earlier = earlier_inputs.flat_map { |f| JSON.parse(File.read(f)).map { |p| p.fetch('id') } }
  abort 'Previously evaluated paper' unless (gold.keys & earlier).empty?
end
if phase_sample
  abort 'Phase inputs changed' unless sha(data)=='d64e9c3250f88aaf85c531b3ee9e8f1c86196ebc58908038df990929c161692a'
  abort 'Phase references changed' unless sha(JSON.generate(gold))=='2b93671b1385cd4a3f06a597dd68671166011c8f84591ba1865d4bc7307dde26'
elsif endpoint_sample
  abort 'Endpoint inputs changed' unless sha(data)=='e62e8624b00d7e904ecda04c43cd1c1d92537d1cd6682f41570055154ebcbf48'
  abort 'Endpoint references changed' unless sha(JSON.generate(gold))=='290081b82ee2b28c84d214cf0ed3891f527d27133aa956f3f0f5c665ff2830a9'
elsif route_sample
  abort 'Route inputs changed' unless sha(data)=='c97ce95667de8d05b3e2539e221258b633e3db0e926e540e7238075309fb2da4'
  abort 'Route labels changed' unless sha(JSON.generate(gold))=='a88dcb76f77b201fa71a219c891f3e76f4251e9b9f5c0ae3e9690fdaaf22c60c'
elsif contrast_sample
  abort 'Contrast inputs changed' unless sha(data)=='93db4c711dda6e1689938fc4f4ed44499b36fe87c7ad7597ba8df33d9c6307ce'
  abort 'Contrast labels changed' unless sha(JSON.generate(gold))=='e6f5a206c8519485d254254586e120c37b6073da687c16d7f70596cce6582ce9'
elsif entity_sample
  abort 'Entity inputs changed' unless sha(data)=='17b36dcfdfc63386b7a099191c5476f47c7a1ae48f7a27743c3f7b36f68c05cb'
  abort 'Entity labels changed' unless sha(JSON.generate(gold))=='85d450e3d7b265b9d4fee620cfd2d127647e041563644dafa312bce5671ed213'
elsif scope_sample
  abort 'Scope inputs changed' unless sha(data)=='dafedfc69fdb199142ddd6b413bc900ce05249077c3e13701f0a5b864c516bda'
  abort 'Scope labels changed' unless sha(JSON.generate(gold))=='283ef192655d39a8c55e3c77564e9caac837c9dc23767c39f7e57b5be8967edb'
elsif targeted
  abort 'Collective/visit inputs changed' unless sha(data)=='779345060e5abfb78db7c653890877088f213786282951fe25b252cd204626a8'
  abort 'Collective/visit labels changed' unless sha(JSON.generate(gold))=='8bf64537e00dd93ac426c2ff9fa3eef34b60135252867786fb0131390c9b7cf8'
elsif attribution
  abort 'Attribution inputs changed' unless sha(data)=='631eb63b59e68eeeabe11fe85d37cdf8fbf39b03fd2cda48f44a88feeee38ba1'
  abort 'Attribution labels changed' unless sha(JSON.generate(gold))=='a3a0993ff329d94d89299b44e60857cf8818b1142a452c65d9deb7ae25e185c1'
elsif prospective
  abort 'Prospective inputs changed' unless sha(data)=='6b36dacbce3739515d4688e70534e607b3bd7a7bf06badf5082db33d3d49344a'
  abort 'Prospective labels changed' unless sha(JSON.generate(gold))=='5c914c3056a424ec27a1841ee86b68fb39a360851474b9e17d84b466adcb3271'
elsif cohort
  abort 'Cohort inputs changed' unless sha(data)=='9ea876f9c588c0c1d2839f0035cb79458707bc298fc2b2c1ec6653da2019e763'
  abort 'Cohort labels changed' unless sha(JSON.generate(gold))=='dc2edd60227edcc61970342f88c3fb702aae8207f30617eee895d60d6778174c'
elsif transfer
  abort 'Records cohort changed' unless sha(data)=='a2ebfb762a283ba30f65dba0c85ede63b3c61b2efbccffb5b46f9f5d28d68531'
  abort 'Records labels changed' unless sha(JSON.generate(gold))=='31cbbe78fdc96a57e38f5f998e05f697099bcca3e14310b683140f3e8556c465'
elsif reconstruction
  abort 'Structure cohort changed' unless sha(data)=='b9624faaa26098aeeb8f526090b3bb13775d7c72a1efea5fa701da4a608cd54b'
  abort 'Structure labels changed' unless sha(JSON.generate(gold))=='65e0aef87c780b99e883b98ceb1d81ba0ca0165ef3c2cc26ae0fb6112267831a'
elsif screening
  abort 'Screening cohort changed' unless sha(data)=='6f5123b462bbe1c18f6c5eee766050cae3ac1608ee764d6a70ec001a8cb9ed7d'
  abort 'Screening labels changed' unless sha(JSON.generate(gold))=='5c6875ffaf20b706f14b53a779b9878ab2b2f8568244e301e960f795f82e0d42'
elsif followup
  abort 'Follow-up cohort changed' unless sha(data)=='a2f469ba28145f2de4ee19820dd167754f82fe08b9118fb7c9419112191a5188'
  abort 'Follow-up labels changed' unless sha(JSON.generate(gold))=='db3293ecc54bf5c13fc331b013934a977daddce26c04ef69bf08d29d1bea1da3'
elsif visits
  abort 'Endpoint cohort changed' unless sha(data)=='9fe5d923e3619bde76bb4c02a23fd3daaf731423e5bb164349181fb8a0f8009a'
  abort 'Endpoint labels changed' unless sha(JSON.generate(gold))=='7c84b8a49fe22958233e2b07f2532e48c03488d7f36cb50b09954b54b927bdf7'
elsif measurement
  abort 'Measurement cohort changed' unless sha(data)=='5f7057ff3e80c1d711098e67bfd93ff33b20970781bcb109865b52b257ef0cba'
  abort 'Measurement labels changed' unless sha(JSON.generate(gold))=='61c123a07de08e4d1121925fda8d818554253fcf66ddd667628ddb3cfab57f28'
elsif validation
  abort 'Validation cohort changed' unless sha(data)=='baaba995e931635a3bd7372f8db87e37b7f38cc6e6337848da8cde63b3ab32b2'
  abort 'Validation labels changed' unless sha(JSON.generate(gold))=='ff41a965caddb8fbe536cf105d9f6ccaf6588c0d92018364f1dead2fe5c0a1ee'
elsif links
  abort 'Cross-section cohort changed' unless sha(data)=='2da5b1c16a664792bed331be4eacbebc3b6d6f31f76ae4c87bfb195aa6aa4bb5'
  abort 'Cross-section labels changed' unless sha(JSON.generate(gold))=='02a9bb06728fd34930ad7bcef0d50bbd92b40409ef69a50f9225ba2a0ea72f6f'
elsif binding
  abort 'Binding cohort changed' unless sha(data)=='9381de33492ca7b6c7788b9fb523822212b0229e983e6b0e38b79b7252e0d425'
  abort 'Binding labels changed' unless sha(JSON.generate(gold))=='6d4e314e1c87c58fcf0229111912d255cb5103f34c6f8a6fe79999f7d5a1c69c'
elsif blind
  abort 'Holdout changed' unless sha(data)=='6027b8c67627e52b99b4f23862ed58b0fe46ab97cc6b60c6002b0ea0a3d00864'
  abort 'Holdout references changed' unless sha(JSON.generate(gold))=='7e60c4b46e483050d7975fd4c4bcf0c78f8a1e9af989e0d9263db32a057ecf30'
else
  abort 'Independent cohort changed' unless sha(data)=='c658484ea138c037b5075c363ea69cd401a734f602edefe19bf0e59c63d1575f'
  abort 'Independent references changed' unless sha(JSON.generate(gold))=='627f59722604eec7c4ecbeade5f530aace39ba3bab44565318a6fa923533d46d'
end
puts "Papers: #{papers.size}; decisions: #{gold.values.group_by { |v| v[:decision] }.transform_values(&:size)}"
puts "Inputs: #{sha(data)}; annotations: #{sha(JSON.generate(gold))}"
path = prefix+'-papers.json'
File.open(path,'wx') { |f| f.write(data) } unless File.exist?(path)
abort 'Input mismatch' unless File.read(path) == data

# Post-run diagnostic only. Presence of three names is not a relation.
def label_words(s)
  ' '+s.downcase.gsub(/[^\p{L}\p{N}]+/,' ').strip.sub(/\Athe /,'')+' '
end

def audit_treatments(run, gold)
  # Development assertions, never passed to the inference process.
  rows=run.map { |r| [r.fetch('id'),r] }.to_h
  route=rows.fetch('4602159')
  result=route.fetch('comparison')
  quote=route.fetch('citation')
  raise 'Wrong route attribution' unless
    result.values_at('intervention','comparator','outcome','direction')==
      ['topical lidocaine','intravenous lidocaine','cough','higher'] &&
    quote['page']==gold.fetch('4602159')[:page] &&
    quote.fetch('answerSpan').include?('topical compared with intravenous lidocaine (46% vs. 26%; P = 0.004)')
  expected={
    '4118506'=>['pain score',[8,16,10],[
      ['Saline concentration','0.9%'],['First time','after LAI'],['First p-value','0.009'],
      ['Second time','in the immediate postprocedure period'],['Second p-value','0.001']]],
    '4868921'=>['reverse Stroop',[2,2],[
      ['LT','3.22'],['WL','1.59'],['Endpoint test','adjusted p = 0.015']]]
  }
  expected.each do |id,(endpoint,pages,fields)|
    row=rows.fetch(id)
    record=row.fetch('cohort')
    sources=record.fetch('anchors').map { |a| a.fetch('source') }
    raise "Lost treatment link: #{id}" unless record['kind']=='treatmentContext' &&
      record['endpoint']==endpoint && sources.map { |s| s.fetch('page') }==pages &&
      sources.last.fetch('answerSpan').include?(gold.fetch(id)[:span])
    raise "Treatment or endpoint mismatch: #{id}" unless
      record.fetch('fields')[0...-1].map { |f| f.values_at('label','value') }==fields
  end
  puts 'Treatment audit: route order, paired times, means and endpoint tests passed'
end

def audit_components(sample,run,gold)
  # Development checks only. Validate exact pairs and their source roles,
  # not merely the presence of every value somewhere in the paragraph.
  cases={
    'ei-contrasts'=>{
      '1713239'=>['FEV1',[4,4,6],[['First active arm','budesonide/formoterol'],
        ['Second active arm','salbutamol'],['Endpoint','FEV1'],['Both active treatments','p < 0.0001']]],
      '5381869'=>['CM displacement',[6,8,22,22],[['Ranked endpoint','CM displacement'],['Group coding','sham 0 vs active 1']]],
      '4276527'=>['storage of dietary FA',[4,10,10,6],[['Treatment label','E2'],['Endpoint label','FA']]]
    },
    'ei-routes'=>{
      '5840469'=>['esophageal strictures',[5,3,7],[['Endpoint 1','length'],['Test 1','P = 0.080'],
        ['Endpoint 2','diameter'],['Test 2','P = 0.061'],['Reported group','PGA plus stent group']]]
    }
  }
  return unless cases.key?(sample)
  rows=run.map { |r| [r.fetch('id'),r] }.to_h
  cases.fetch(sample).each do |id,(endpoint,pages,expected)|
    record=rows.fetch(id).fetch('cohort')
    sources=record.fetch('anchors').map { |a| a.fetch('source') }
    raise "Missing source or endpoint: #{id}" unless record.fetch('endpoint')==endpoint &&
      sources.map { |s| s.fetch('page') }==pages &&
      sources.last.fetch('answerSpan').include?(gold.fetch(id)[:span])
    fields=record.fetch('fields').map { |f| f.values_at('label','value') }
    if id=='4276527'
      raise 'Crossover subset lost' unless fields.shift==['Study design',sources.first.fetch('answerSpan')] &&
        sources.first.fetch('answerSpan').include?('subset') &&
        sources[1..2].map { |s| s.fetch('answerSpan') }==['estradiol (E2)','fatty acids (FA)']
    end
    raise "Misassigned test: #{id}" unless fields==expected+[['Reported result',sources.last.fetch('answerSpan')]]
  end
  if sample=='ei-contrasts'
    withheld={
      '3314673'=>'beforeAfter', '3376511'=>'multipleTests', '4202567'=>'interaction',
      '4296355'=>'separateVisits', '4334844'=>'beforeAfter', '4663612'=>'condition',
      '5551190'=>'postHoc', '5771358'=>'conflictingOnsets'
    }
    withheld.each do |id,gap|
      row=rows.fetch(id)
      raise "Missing gap explanation or unexpected comparison: #{id}" if row['comparison'] ||
        !row['verdict'].nil? || row.fetch('passageTrace').map { |t| t['contrastGap'] }.compact.uniq!=[gap]
    end
    puts 'Named-entity audit: three reviewed outcomes and eight distinct cases withheld'
  end
  puts "Component audit: #{sample} source roles and endpoint fields passed"
end

def audit_scope(run,gold)
  # Development-only cases. Preserve the distinction between the
  # independently annotated reference and our own field-level checks.
  expected={
    '2869037'=>['timeWindows',4,["within 48\u00a0h","F","between 4 and 16\u00a0h","p\u00a0<\u00a00.05"]],
    '3701988'=>['strata',3,['elderly','16.5%','p < 0.0001','younger patients','8.5%','p = 0.016']],
    '5807541'=>['studyPhases',5,['39%',"P\u2009=\u20090.002",'21-days','35%']],
    '5966460'=>['withinArms',2,['placebo gel formulations','2 hours post-gel','carbopol',
      '(76/382 proteins (19.9%), p < 0.017)','HEC','(36/382 (9.4%), p < 0.0073)']]
  }
  expected.each do |id,(kind,count,fields)|
    record=run.find { |r| r['id']==id }.fetch('studyScope')
    sources=record.fetch('anchors').map { |anchor| anchor.fetch('source') }
    raise "Scope anchors changed: #{id}" unless record.fetch('kind')==kind &&
      sources.size==count && sources.last['page']==gold.fetch(id)[:page] &&
      sources.last.fetch('answerSpan').include?(gold.fetch(id)[:span])
    raise "Transferred scope: #{id}" unless record.fetch('fields').map { |f| f.fetch('value') }==fields
  end
  puts "Scope audit: #{expected.size} complete references, #{expected.values.sum { |v| v[2].length }} field checks"
end

def audit_reconstruction(run, gold)
  # Development assertions only. Do not import into the Swift harness.
  expected={
    '2848004'=>['pairedMeasurements',[6,6],{'Visit'=>'at Week 12','indacaterol 150 μg o.d.'=>'1.48 ± 0.018 L',
                 'placebo'=>'1.35 ± 0.019 L','Reported difference'=>'130 ± 24 mL','Test'=>'p < 0.001'}],
    '3379583'=>['subset',[22],{'Subset'=>'postprandial values','First group'=>'insulin detemir','Second group'=>'control'}],
    '3916855'=>['table',[29,29,29],{'First column'=>'Vitamin A','Second column'=>'Placebo',
                 'First entry'=>'4.38 (3.15, 5.62)','Second entry'=>'1.34 (0.95, 2.7)','Marked test'=>'p  < 0.01'}],
    '4310883'=>['unordered',[23,23],{'Named group'=>'alvimopan','Unassigned values'=>'8% vs. 25%','Test'=>'p = 0.030'}],
    '4796902'=>['proxy',[8],{'Observed measure'=>'more time and trials','Group'=>'Noise condition','Relative to'=>'Silence condition'}],
    '5754508'=>['interaction',[29,6],{'Exposure'=>'LPS','Comparator'=>'placebo','Test'=>'interaction P < 0.001'}]
  }
  rows=run.map { |r| [r['id'],r] }.to_h
  expected.each do |id,(kind,pages,values)|
    record=rows.fetch(id).fetch('reconstruction')
    raise "Wrong evidence type: #{id}" unless record.fetch('kind')==kind
    sources=record.fetch('anchors').map { |a| a.fetch('source') }
    raise "Lost source: #{id}" unless sources.map { |s| s.fetch('page') }==pages
    fields=record.fetch('fields').map { |f| f.values_at('label','value') }.to_h
    raise "Field mismatch: #{id}" unless values.all? { |k,v| fields[k]==v }
    raise "Lost complete rationale: #{id}" unless sources.any? { |s|
      s['page']==gold[id][:page] && s['answerSpan'].include?(gold[id][:span])
    }
  end
  puts "Reconstruction development audit: #{expected.size} complete rationales, #{expected.values.sum { |v| v[2].size }} field checks"
end

# Post-run development checks, separate from the untouched ei-cohort set.
def audit_cohort(sample,run,gold)
  cases={
    'ei-structure'=>['4223523',[65,6],{'Study population'=>'Participants',
      'Intervention'=>'olanzapine','Comparator'=>'placebo'}],
    'ei-records'=>['5518919',[46,6],{'Study population'=>'79 adults',
      'Intervention'=>'probiotic','Comparator'=>'placebo','probiotic'=>'9 (23%)','placebo'=>'10 (26%)'}]
  }
  return unless cases.key?(sample)
  id,pages,expected=cases.fetch(sample)
  record=run.find { |r| r['id']==id }.fetch('cohort')
  sources=record.fetch('anchors').map { |a| a.fetch('source') }
  raise 'Cohort anchor regression' unless sources.map { |s| s['page'] }==pages &&
    sources.last['answerSpan'].include?(gold[id][:span])
  actual=record.fetch('fields').map { |f| f.values_at('label','value') }.to_h
  raise 'Population or estimate mismatch' unless actual.reject { |k,_| ['Reported result','Allocation'].include?(k) }==expected
  raise 'Misattributed population' unless actual['Allocation']==sources.first['answerSpan'] &&
    actual['Reported result']==sources.last['answerSpan']
  puts "Reconstruction cohort audit: #{id} placement and values passed"
end

# indexText uses a temporary book UUID as the digest. Validate it locally;
# compare stable locations only after checking the pinned inputs and IDs.
def audit_retention(before,after)
  id=before.fetch('id')
  raise "Wrong paper: #{id}" unless after.fetch('id')==id
  raise "Unblocked provider decline: #{id}" if before.fetch('declined') && !after.fetch('declined')
  location=->(s) {
    raise "Wrong text origin: #{id}" unless s.dig('origin','digest')==s.fetch('book')
    s.values_at('page','offset','quote','answerSpan')
  }
  %w[review additional context].each do |field|
    lost=before.fetch(field).map(&location)-after.fetch(field).map(&location)
    raise "Lost #{field} source: #{id}" unless lost.empty?
  end
  links=->(row) {
    row.fetch('linked').flat_map do |path|
      path.fetch('definitions').map { |d| [location[path.fetch('result')],location[d]] }
    end
  }
  raise "Dropped definition: #{id}" unless (links[before]-links[after]).empty?
  %w[reconstruction cohort statistics studyScope].each do |field|
    next unless before[field]
    pair=[before,after].map do |row|
      record=row[field]
      next unless record
      [record.values_at('kind','endpoint','fields'),record.fetch('anchors').map { |a| location[a.fetch('source')] }]
    end
    raise "Changed #{field} evidence: #{id}" unless pair.first==pair.last
  end
end

baseline = nil
failures = []
ARGV.each do |name|
  abort 'Invalid run name' unless name.match?(/\Arevision\d+-(apple|verifier)\z/)
  run = JSON.parse(File.read("#{prefix}-#{name}.json"))
  raise unless run.map { |r| r['id'] } == papers.map { |p| p[:id] }
  scores = Hash.new { |h,k| h[k]=[] }
  chars = Hash.new(0)
  counts = Hash.new(0)
  directions = Hash.new(0)
  binding_counts = Hash.new(0)
  labels = Hash.new(0)
  stages = Hash.new(0)
  reference_stops = Hash.new(0)
  reference_gaps = Hash.new(0)
  reference_counts = Hash.new(0)
  strata = Hash.new { |h,k| h[k]=Hash.new(0) }
  structures=Hash.new(0)
  run.each_with_index do |row,i|
    id=row['id']
    if targeted
      stratum = strata_by_id ? strata_by_id.fetch(id) : (collective_ids.include?(id) ? :collective : :visit)
      group=strata[stratum]
      group[:papers]+=1
      group[:published]+=1 if row['comparison']
    end
    primary,extra,context,review=row.values_at('primary','extra','context','review')
    key = ->(s) { s.values_at('page','offset','quote') }
    if baseline
      audit_retention(baseline[i],row) if ENV['PRESERVE_EVIDENCE']=='1'
      %w[primary extra].each { |k| raise "Changed #{k}" unless row[k].map(&key)==baseline[i][k].map(&key) }
      raise 'Lost verdict' if !baseline[i]['verdict'].nil? && baseline[i]['verdict']!=row['verdict']
      # An observed comparison can have no causal yes/no verdict. Preserve
      # its direction, roles and literal source across document re-indexing.
      if baseline[i]['comparison']
        fields=%w[page offset quote answerSpan]
        prior=baseline[i].fetch('citation').values_at(*fields)
        raise "Lost comparison or citation for #{id}" unless
          row['comparison']==baseline[i]['comparison'] && row['citation']&.values_at(*fields)==prior
      end
    end
    citation=row['citation']
    additional=row.fetch('additional',[])
    paths=row.fetch('linked',[])
    binding_counts[:definitions]+=1 if row['hasDefinitions']
    binding_counts[:linked]+=1 unless paths.empty?
    binding_counts[:cross_page]+=1 if paths.any? { |path|
      path['definitions'].any? { |d| d['page']!=path['result']['page'] }
    }
    binding_counts[:linked_reference]+=1 if paths.any? { |path|
      result=path.fetch('result')
      span=result.fetch('answerSpan')
      result['page']==gold[id][:page] && (span.include?(gold[id][:span]) || gold[id][:span].include?(span))
    }
    linked_sources=paths.flat_map do |path|
      raise 'Unanchored link' if path.fetch('definitions').empty?
      anchors=path.fetch('definitions')+[path.fetch('result')]
      anchors.each do |s|
        raise 'Unresolved role citation' if s.fetch('answerSpan').empty?
        raise 'Wrong document' unless s.fetch('book')==primary.first.fetch('book') &&
          s.fetch('origin').fetch('digest')==primary.first.fetch('origin').fetch('digest')
      end
      anchors
    end
    sources_by_type={}
    %w[reconstruction cohort statistics studyScope].each do |type|
      record=row[type]
      next unless record
      raise 'Review leaked into decision' if row['comparison'] || !row['verdict'].nil? || row['declined']
      structured=record.fetch('anchors').map { |a| a.fetch('source') }
      sources_by_type[type]=structured
      if type=='studyScope'
        fields=record.fetch('fields').map { |f| f.fetch('value') }
        if record['kind']=='studyPhases'
          main,extension=structured.last(2)
          raise 'Unanchored phase switch' unless structured.size==5 && main['page']==extension['page'] &&
            (1..3).include?(extension['offset']-main['offset']-main['quote'].encode('UTF-16LE').bytesize/2) &&
            fields.size==4 && fields.first(2).all? { |v| main['answerSpan'].include?(v) } &&
            fields.last(2).all? { |v| extension['answerSpan'].include?(v) } &&
            [main,extension].all? { |s| s['answerSpan'].include?(record['endpoint']) }
        else
          result=structured.last.fetch('answerSpan')
          raise 'Estimate outside result' unless result.include?(record['endpoint']) &&
            fields.all? { |v| result.include?(v) }
        end
      end
      local_tests=record.fetch('fields').select { |f| f.fetch('label')=='Endpoint test' }
      unless local_tests.empty?
        sentence=(type=='statistics' ? structured.first : structured.last).fetch('answerSpan')
        raise 'Missing or repeated endpoint test' unless local_tests.size==1 && sentence.include?(local_tests.first.fetch('value'))
        raise 'Endpoint outside statistical statement' unless sentence.include?(record.fetch('endpoint'))
        structures[:local_tests]+=1
      end
      if type=='statistics'
        literal=structured.first.fetch('answerSpan')
        raise 'Unanchored estimate' unless record.fetch('fields').first(2).all? { |f|
          literal.include?(f.fetch('label')) && literal.include?(f.fetch('value'))
        }
      end
      if type=='cohort'
        raise 'Missing separate Methods and Results' unless structured.size>=2 &&
          structured.first.values_at('page','offset')!=structured.last.values_at('page','offset')
        raise 'Endpoint outside result' unless structured.last.fetch('answerSpan').include?(record['endpoint'])
        if record['kind']=='componentTests'
          statement=structured.last.fetch('answerSpan')
          values=record.fetch('fields').map { |f| f.values_at('label','value') }.to_h
          raise 'Detached component result' unless values.fetch('Reported result')==statement
          if values.key?('Test 1')
            pairs=[1,2].map { |n| "#{values.fetch("Endpoint #{n}")} (#{values.fetch("Test #{n}")})" }
            raise 'Test migrated across components' unless statement.include?(pairs.join(' and ')+' of '+record['endpoint'])
          else
            raise 'Test migrated across arms' unless statement.include?(
              values.fetch('Endpoint')+' (both active treatments '+values.fetch('Both active treatments')+' versus placebo)')
          end
        elsif record['kind']=='rankedOutcome'
          raise 'Ranking with no adjacent group key' unless structured.size==4 &&
            structured[-2]['page']==structured.last['page'] && structured[-2]['answerSpan'].include?('sham 0 vs active 1') &&
            record.fetch('fields').map { |f| f['label'] }==['Ranked endpoint','Group coding','Reported result']
        end
        if record['kind']=='treatmentContext'
          finding=structured.last.fetch('answerSpan')
          details=record.fetch('fields')
          raise 'Missing full treatment result' unless details.last.fetch('value')==finding
          details.each do |f|
            next if ['Combination regimen','Saline concentration','Study design'].include?(f.fetch('label'))
            raise 'Detached treatment detail' unless finding.include?(f.fetch('value'))
          end
          timed=details.select { |f| f.fetch('label').end_with?('p-value') }
          unless timed.empty?
            raise 'Ambiguous ordered tests' unless timed.size==2 && finding.include?(timed.map { |t| t.fetch('value') }.join(' and ')+' respectively')
          end
        end
        if record['kind']=='scopedContrast'
          finding=structured.last.fetch('answerSpan')
          raise 'Missing contrast test' unless local_tests.size==1
          raise 'Detached contrast field' unless record.fetch('fields').all? { |f| finding.include?(f.fetch('value')) }
          raise 'Incomplete result' unless record.fetch('fields').last.fetch('value')==finding
        end
        if record['kind']=='entityContext'
          report=structured.last.fetch('answerSpan')
          raise 'Detached contextual finding' unless record.fetch('fields').last.fetch('value')==report
          raise 'Unanchored contextual role' unless record.fetch('fields').all? { |f|
            source_text=f.fetch('label') =~ /label|criterion|Endpoint|Reported result/ ? report : structured.first.fetch('answerSpan')
            source_text.include?(f.fetch('value'))
          }
          structures[:entity_review]+=1
        end
        if %w[grouped qualified listed].include?(record['kind'])
          setup_text,result_text=structured.map { |s| s.fetch('answerSpan') }
          details=record.fetch('fields')
          raise 'Wrong context or result' unless structured.size==2 && details.last(2).map { |f| f.fetch('value') }==[setup_text,result_text]
          raise 'Field outside contrast' unless details[0...-2].all? { |f| result_text.include?(f.fetch('value')) }
          if record['kind']=='grouped'
            arm_labels=details[0...3].map { |f| f.fetch('value') }
            raise 'Unbound joint arms' unless arm_labels.uniq.size==3 && arm_labels.all? { |l| setup_text.include?("("+l+")") }
          end
        end
        if record['kind']=='collective'
          result=structured.last.fetch('answerSpan')
          details=record.fetch('fields').drop(3).reject { |f| ['Allocation','Reported result'].include?(f.fetch('label')) }
          raise 'Collective field outside result' unless details.all? { |f| result.include?(f.fetch('value')) }
          field_names=details.map { |f| f.fetch('label') }
          raise 'Duplicated shared observation' if field_names.include?('Shared observation') &&
            field_names.sort!=['Shared observation','Visit']
          raise 'Unscoped collective test' if field_names.include?('Reported test') &&
            (field_names.count('Visit')!=1 || field_names.count('Reported test')!=1)
        end
        structures[:cohort_reference]+=1 if structured.last['page']==gold[id][:page] &&
          structured.last['answerSpan'].include?(gold[id][:span])
        structures[:cross_page]+=1 if structured.first['page']!=structured.last['page']
      end
      literals=structured.map { |a| a.fetch('answerSpan') }
      raise 'Empty reconstruction' if structured.empty? || literals.any?(&:empty?)
      structured.each do |source|
        raise 'Unrelated reconstruction' unless source['book']==primary.first['book'] &&
          source.fetch('origin').fetch('digest')==primary.first.fetch('origin').fetch('digest')
        unit=source['supportSentence'] || source.fetch('quote')
        raise 'Ambiguous reconstruction' unless source['quote'].scan(unit).size==1 &&
          unit.scan(source['answerSpan']).size==1
      end
      ([record.fetch('endpoint')]+record.fetch('fields').map { |field| field.fetch('value') }).each do |value|
        raise 'Nonliteral field' unless !value.empty? && literals.any? { |literal| literal.include?(value) }
      end
      structures[:records]+=1
      structures[:anchors]+=structured.size
      structures[record.fetch('kind')]+=1
      structures[:full]+=1 if structured.any? { |a|
        a['page']==gold[id][:page] && a['answerSpan'].include?(gold[id][:span])
      }
      structures[:overlap]+=1 if structured.any? { |a|
        a['page']==gold[id][:page] && (a['answerSpan'].include?(gold[id][:span]) || gold[id][:span].include?(a['answerSpan']))
      }
    end
    structured=sources_by_type.values.flatten
    (primary+extra+context+review+additional+linked_sources+structured+[citation].compact).each do |source|
      text = papers[i][:paragraphs].fetch(source.fetch('page')).encode('UTF-16LE').b
      literal = source.fetch('quote').encode('UTF-16LE').b
      raise 'Wrong offset' unless text.byteslice(source.fetch('offset')*2,literal.bytesize)==literal
      if source['answerSpan']
        raise 'Nonliteral answer' unless source['quote'].include?(source['answerSpan'])
      end
    end
    if row.key?('bindings')
      if row.key?('passageTrace')
        # Recreate annotate's existing source order. Only the scorer can
        # tell which entries contain the independently reviewed rationale.
        original=primary+extra
        unique=context.first(19).reject { |s| original.any? { |o|
          o.values_at('book','page','quote')==s.values_at('book','page','quote')
        } }
        pool=original+unique+additional
        traces=row.fetch('passageTrace')
        raise 'Incomplete passage trace' unless pool.size==traces.size
        if traces.any? { |t| t['contrastGap'] }
          raise 'Diagnostic escaped refusal' if row['comparison'] || !row['verdict'].nil? || row['declined']
        end
        stops=[]
        pool.zip(traces).each do |source,trace|
          raise 'Mismatched passage trace' unless source.values_at('book','page')==trace.values_at('book','page')
          next unless source['page']==gold[id][:page] && source['quote'].include?(gold[id][:span])
          stop=trace['preflightReason'] || trace.fetch('outcome')
          reference_stops[stop]+=1
          stops << trace
          trace.fetch('attribution',{}).each { |reason,count| reference_gaps[reason]+=count }
        end
        [reference_counts,group].compact.each do |totals|
          totals[:retrieved]+=1 unless stops.empty?
          totals[:gap_explained]+=1 if stops.any? { |t| t['contrastGap'] }
          totals[:passed_screen]+=1 if stops.any? { |t| !t['preflightReason'] && t.key?('trialCandidates') }
          totals[:candidate]+=1 if stops.any? { |t| !t['preflightReason'] && t.fetch('trialCandidates',0)>0 }
          totals[:bound]+=1 if stops.any? { |t| !t['preflightReason'] && t.fetch('trialBindings',0)>0 }
          totals[:entity_review]+=1 if stops.any? { |t| t['entityScreen']=='review only' }
          totals[:context_recovery]+=1 if !stops.empty? && stops.all? { |t| t['preflightReason'] } &&
            stops.any? { |t| t['entityScreen']=='review only' }
        end
      end
      row.fetch('stages').each { |stage,count| stages[stage]+=count }
      labels[:screened_out]+=1 if (row['stages'].keys-['preflight','Contradicted']).empty?
      roles=papers[i][:question].match(/\ADid (.+?) affect (.+?) compared with (.+?)\?\z/).captures.map { |s| label_words(s) }
      in_span=roles.map { |s| label_words(gold[id][:span]).include?(s) }
      labels[:intervention]+=1 if in_span[0]
      labels[:outcome]+=1 if in_span[1]
      labels[:comparator]+=1 if in_span[2]
      labels[:both_arms]+=1 if in_span[0] && in_span[2]
      labels[:all_in_reference]+=1 if in_span.all?
      labels[:none]+=1 if in_span.none?
      labels[:all_in_one_candidate]+=1 if (primary+extra+context).any? { |s|
        passage=label_words(s['quote'])
        roles.all? { |role| passage.include?(role) }
      }
      article=papers[i][:paragraphs].map { |s| label_words(s) }
      labels[:all_in_article]+=1 if roles.all? { |role| article.any? { |s| s.include?(role) } }
      binding_counts[:with_candidates]+=1 if row.fetch('candidates')>0
      binding_counts[:bound]+=1 if row.fetch('bindings')>0
      binding_counts[:on_reference]+=1 if review.any? { |s|
        anchor=s['answerSpan']
        s['page']==gold[id][:page] && anchor && (anchor.include?(gold[id][:span]) || gold[id][:span].include?(anchor))
      }
      comparison=row['comparison']
      raise 'Unbound binary verdict' if !row['verdict'].nil? && !comparison
      if comparison
        direction={'higher'=>'1','lower'=>'-1','notSignificant'=>'0'}.fetch(comparison.fetch('direction'))
        raise 'Invalid causal verdict' if !row['verdict'].nil? && (!row['verdict'] || direction=='0')
        binding_counts[:published]+=1
        binding_counts[:correct]+=1 if direction==gold[id][:decision]
        anchor=citation.fetch('answerSpan')
        if citation['page']==gold[id][:page] && (anchor.include?(gold[id][:span]) || gold[id][:span].include?(anchor))
          binding_counts[:anchored]+=1
        end
      end
    end
    pools = {'primary'=>primary,'supplement'=>extra,'original'=>primary+extra,
             'context'=>context,'review'=>review,'expanded'=>primary+extra+context}
    if row.key?('linked')
      pools['withLinked']=pools['expanded']+additional
      pools['reviewWithLinks']=review+paths.map { |path| path.fetch('result') }
      # Only credit a new record when a single highlighted literal contains
      # the full rationale, not an adjoining sentence in its parent passage.
      pools['reviewWithRecords']=pools['reviewWithLinks']+sources_by_type.fetch('reconstruction',[]).map { |s| s.merge('quote'=>s.fetch('answerSpan')) }
      result=sources_by_type.fetch('cohort',[]).last
      pools['reviewWithCohort']=pools['reviewWithRecords']+(result ? [result.merge('quote'=>result.fetch('answerSpan'))] : [])
      measured=sources_by_type.fetch('statistics',[]).first
      pools['reviewWithStatistics']=pools['reviewWithCohort']+(measured ? [measured.merge('quote'=>measured.fetch('answerSpan'))] : [])
      scope=sources_by_type.fetch('studyScope',[])
      results=row.dig('studyScope','kind')=='studyPhases' ? scope.last(2) : scope.last(1)
      pools['reviewWithScope']=pools['reviewWithStatistics']+results.map { |s| s.merge('quote'=>s.fetch('answerSpan')) }
    end
    # Secondary diagnostic: identical per-query text budget, cutting the
    # ranked stream at the last visible character. Never join disjoint hits.
    budget=extra.first(3).sum { |s| s['quote'].size }
    chars['supplement']+=budget
    chars['context']+=context.first(3).sum { |s| s['quote'].size }
    pools['contextLimited']=context.map do |s|
      visible=s['quote'][0,budget]
      budget-=visible.size
      s.merge('quote'=>visible)
    end
    pools.each do |k,pool|
      rank=pool.index { |s| s['page']==gold[id][:page] && s['quote'].include?(gold[id][:span]) }
      if baseline && %w[expanded review].include?(k)
        prior=k=='review' ? baseline[i]['review'] : baseline[i].values_at('primary','extra','context').flatten
        if !rank && prior.any? { |s| s['page']==gold[id][:page] && s['quote'].include?(gold[id][:span]) }
          failures << "#{name}: lost #{k} reference for #{id}"
        end
      end
      scores[k] << (rank && rank+1)
      group[:review]+=1 if targeted && k=='reviewWithScope' && rank
      counts[k]+=pool.size
      directions[gold[id][:decision]]+=1 if k=='expanded' && rank
    end
  end
  puts "#{name}: verdicts=#{run.count{|r| !r['verdict'].nil?}}, declines=#{run.count{|r|r['declined']}}"
  puts "Reconstruction (review only): #{structures}"
  puts "Targeted strata: #{strata}" if targeted
  if contrast_sample && (name.match?(/\Arevision4[678]-(apple|verifier)\z/) || ENV['AUDIT_TREATMENT']=='1')
    audit_treatments(run,gold)
  end
  audit_components(prefix,run,gold) if name.match?(/\Arevision4[78]-(apple|verifier)\z/) || ENV['AUDIT_COMPONENTS']=='1'
  audit_scope(run,gold) if endpoint_sample && (name.match?(/\Arevision48-(apple|verifier)\z/) || ENV['AUDIT_SCOPE']=='1')
  audit_cohort(prefix,run,gold) if name.match?(/\Arevision34-apple\z/) || ENV['AUDIT_COHORT']=='1'
  if prefix=='ei-screen' && (name.match?(/\Arevision3[234]-/) || ENV['AUDIT_STRUCTURE']=='1')
    audit_reconstruction(run,gold)
  end
  puts "Candidates before and after: #{counts['original']}, #{counts['expanded']}; top-three chars: #{chars}; complete spans by label: #{directions}"
  scores.each do |k,ranks|
    puts "#{k} @1,3,6,all: #{[1,3,6,100].map { |cut| ranks.compact.count { |n| n<=cut } }.join('/')}"
  end
  if baseline || prefix!='ei'
    failures << "#{name}: no complete evidence gain" unless scores['expanded'].compact.size > scores['original'].compact.size
    failures << "#{name}: no equal-size gain" unless scores['context'].compact.count { |n| n<=3 } > scores['supplement'].compact.count { |n| n<=3 }
  end
  if run.first.key?('bindings')
    if run.first.key?('passageTrace')
      puts "Reference papers: #{reference_counts}; passage stops: #{reference_stops}; attribution gaps: #{reference_gaps}"
    end
    puts "Papers by binding stage: #{binding_counts}; abstained=#{papers.size-binding_counts[:published]}"
    puts "Passages: #{stages}"
    puts "Full-label diagnostic: #{labels}"
    failures << "#{name}: no verified comparisons" if binding_counts[:published]==0
    failures << "#{name}: wrong direction" unless binding_counts[:correct]==binding_counts[:published]
    failures << "#{name}: unconfirmed citation" unless binding_counts[:anchored]==binding_counts[:published]
  end
  baseline=run
end
abort failures.join("\n") unless failures.empty?
