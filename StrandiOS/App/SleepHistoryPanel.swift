import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

private enum SleepSignal: String, CaseIterable, Identifiable {
    case score = "sleep_performance"
    case duration = "sleep_total_min"
    case versus = "hours_vs_needed_pct"
    case restorative = "restorative_min"
    case consistency = "sleep_consistency"
    case bed = "in_bed_min"
    case efficiency = "sleep_efficiency"
    case debt = "sleep_debt_min"
    case stress = "sleep_stress"

    var id: String { rawValue }
    var name: String {
        switch self {
        case .score: return String(localized: "Sleep performance")
        case .duration: return String(localized: "Hours of sleep")
        case .stress: return String(localized: "High sleep stress")
        default: return MetricCatalog.metric(key: rawValue, source: "my-whoop")?.title ?? rawValue
        }
    }
    var percent: Bool { [.score, .versus, .consistency, .efficiency].contains(self) }
    var symbol: String {
        switch self {
        case .score, .duration: return "moon.fill"
        case .versus: return "target"
        case .restorative: return "sparkles"
        case .consistency: return "calendar"
        case .bed: return "bed.double.fill"
        case .efficiency: return "chart.bar.fill"
        case .debt: return "hourglass"
        case .stress: return "waveform.path.ecg"
        }
    }
    func format(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        let n = Int(value.rounded())
        return percent ? "\(n)%" : String(format: "%d:%02d", abs(n) / 60, abs(n) % 60)
    }
}

private struct NightReading {
    var values: [SleepSignal: Double] = [:]
    var low: Double?
    var medium: Double?
    var need: Double?
    var rem: Double?
    var deep: Double?
    var start: Int?
    var end: Int?

    // Experimental Baevsky SI bands. Only complete, covered five-minute windows contribute.
    @MainActor func withStress(repo: Repository) async -> NightReading? {
        guard let start, let end, end > start, end - start <= 24 * 3600 else { return nil }
        let intervals = await repo.rrIntervals(from: start, to: end, limit: 160_000)
        guard !intervals.isEmpty, !Task.isCancelled else { return nil }
        let windows = Dictionary(grouping: intervals.filter { $0.ts >= start && $0.ts < end }) { ($0.ts - start) / 300 }
        var counts = [0, 0, 0]
        for (index, beats) in windows where start + (index + 1) * 300 <= end {
            guard let first = beats.map(\.ts).min(), let last = beats.map(\.ts).max(),
                  last - first >= 270, beats.count >= 150,
                  let score = StressIndex.stressIndex(rr: beats), score.isFinite else { continue }
            counts[score < 50 ? 0 : score <= 150 ? 1 : 2] += 5
        }
        guard counts.reduce(0, +) * 60 >= (end - start) / 2 else { return nil }
        var item = self
        item.low = Double(counts[0])
        item.medium = Double(counts[1])
        item.values[.stress] = Double(counts[2])
        return item
    }

    func detail(_ signal: SleepSignal) -> String? {
        switch signal {
        case .duration, .versus:
            guard let need else { return nil }
            return String(localized: "Sleep Need") + "  " + SleepSignal.duration.format(need)
        case .restorative:
            guard let deep, let rem else { return nil }
            return String(localized: "Deep") + " " + signal.format(deep) + "   ·   REM " + signal.format(rem)
        case .stress:
            guard let low, let medium else { return nil }
            return "↓ " + signal.format(low) + "   ·   ≈ " + signal.format(medium) + "   ·   ↑ " + signal.format(values[.stress])
        case .bed:
            guard let start, let end else { return nil }
            return Night.clockString(start) + " – " + Night.clockString(end)
        default: return nil
        }
    }
}

struct SleepHistoryPanel<NightContent: View>: View {
    @EnvironmentObject private var repo: Repository
    let anchor: Date
    let groups: [[CachedSleepSession]]
    let habitual: Int?
    let sessionRevision: Int?
    @Binding var offset: Int
    @ViewBuilder let nightContent: () -> NightContent
    @State private var history: [String: NightReading] = [:]
    @State private var loadedID = ""
    private var requestID: String { "\(repo.deviceId)|\(repo.refreshSeq)|\(groups.count)|\(habitual ?? -1)|\(sessionRevision ?? -1)" }
    @State private var opened: SleepSignal?
    private var key: String { Repository.localDayKey(anchor) }
    private func precedingMonth(_ signal: SleepSignal) -> Double? {
        let prior = (1...30).compactMap { index -> Double? in
            guard let day = Calendar.current.date(byAdding: .day, value: -index, to: anchor) else { return nil }
            return history[Repository.localDayKey(day)]?.values[signal]
        }
        return SleepModel.mean(prior)
    }
    private var week: [Date] { SleepWindow.week.dates(ending: anchor) }

    private func summaryValue(_ signal: SleepSignal, tint: Color) -> some View {
        Button { opened = signal } label: {
            VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                Text(signal.name).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                Text(signal.format(history[key]?.values[signal]))
                    .font(StrandFont.title2).monospacedDigit().foregroundStyle(tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            Button { opened = .duration } label: {
                VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                    HStack {
                        Text(SleepSignal.duration.name).font(StrandFont.subhead)
                        Spacer()
                        Image(systemName: "chevron.right").font(StrandFont.caption)
                    }
                    Text(SleepSignal.duration.format(history[key]?.values[.duration]))
                        .font(StrandFont.rounded(40)).monospacedDigit()
                    if let times = history[key]?.detail(.bed) {
                        Label(times, systemImage: "moon.stars").font(StrandFont.subhead).monospacedDigit()
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Divider()
            HStack(alignment: .top, spacing: NoopMetrics.space3) {
                summaryValue(.bed, tint: StrandPalette.restColor)
                summaryValue(.efficiency, tint: StrandPalette.recovery100)
            }
        }
        .padding(NoopMetrics.cardPadding)
        .background(NoopPanelSurface(tint: StrandPalette.restColor))
    }

    var body: some View {
        VStack(spacing: NoopMetrics.space4) {
            HStack {
                Button { offset += 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .disabled(offset + 1 >= groups.count).accessibilityLabel("Previous night")
                Spacer()
                Text(anchor, format: .dateTime.weekday(.wide).day().month(.wide).year()).font(StrandFont.subhead)
                Spacer()
                Button { offset -= 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .disabled(offset == 0).accessibilityLabel("Next night")
            }
            .background(NoopPanelSurface())
            Button { opened = .score } label: {
                ZStack {
                    Circle().stroke(StrandPalette.restColor.opacity(0.15), lineWidth: 12)
                    Circle().trim(from: 0, to: CGFloat(min(1, max(0, (history[key]?.values[.score] ?? 0) / 100))))
                        .stroke(StrandPalette.restColor.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: NoopMetrics.space2) {
                        Image(systemName: "moon.stars.fill").foregroundStyle(StrandPalette.restColor)
                        Text(SleepSignal.score.format(history[key]?.values[.score]))
                            .font(StrandFont.rounded(50, weight: .bold)).monospacedDigit()
                        Text(SleepSignal.score.name).font(StrandFont.caption)
                    }
                }.frame(width: 226, height: 226).padding(.vertical, NoopMetrics.space4)
            }.buttonStyle(.plain)
            VStack(spacing: 0) {
                ForEach([SleepSignal.versus, .consistency, .efficiency, .stress]) { signal in
                    Button { opened = signal } label: {
                        HStack {
                            Label(signal.name, systemImage: signal.symbol)
                            Spacer()
                            Text(signal.format(history[key]?.values[signal])).bold().monospacedDigit()
                            Image(systemName: "chevron.right").font(StrandFont.caption)
                        }.font(StrandFont.subhead).frame(minHeight: 54).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if signal != .stress { Divider() }
                }
            }
            .padding(.horizontal, NoopMetrics.space4)
            .background(NoopPanelSurface(cornerRadius: 22))
            summary
            nightContent()
            Text("Weekly trends").font(StrandFont.title2).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(SleepSignal.allCases) { signal in
                Button { opened = signal } label: {
                    VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                        HStack {
                            Text(signal.name).font(StrandFont.subhead)
                            Spacer()
                            Text(signal.format(history[key]?.values[signal])).bold()
                            Image(systemName: "chevron.right").font(StrandFont.caption)
                        }
                        if signal != .stress, let mean = precedingMonth(signal) {
                            let comparison = String(localized: "Average") + " · 30 d   " + signal.format(mean)
                            Text(verbatim: comparison)
                                .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        }
                        if let detail = history[key]?.detail(signal) {
                            Text(detail).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        }
                        if signal == .stress && !week.contains(where: { history[Repository.localDayKey($0)]?.values[.stress] != nil }) {
                            Text("No overnight stress readings").font(StrandFont.caption)
                        } else {
                            SleepBars(signal: signal, dates: week, history: history, selected: week.indices.last)
                                .frame(height: NoopMetrics.chartHeight * 0.75)
                        }
                    }
                    .padding(NoopMetrics.space4)
                    .background(NoopPanelSurface(cornerRadius: 20))
                }.buttonStyle(.plain)
            }
        }
        .foregroundStyle(StrandPalette.textPrimary)
        .disabled(loadedID != requestID)
        .task(id: requestID) { await load() }
        .task(id: "\(loadedID)|\(key)") {
            guard loadedID == requestID else { return }
            await loadWeekStress()
        }
        .sheet(item: $opened) { signal in
            NavigationStack {
                SleepPeriodView(initial: signal, anchor: anchor, history: history)
            }.presentationDragIndicator(.visible)
        }
    }

    private func load() async {
        let request = requestID
        let days = repo.days.sorted { $0.day < $1.day }
        let imported = repo.importedSleep
        let need = SleepModel.sleepNeedMin(days: days)
        var result: [String: NightReading] = [:]
        let naps = SleepModel.napSleepMinutesByDay(navDays: groups, habitualMidsleepSec: habitual)
        let credited = days.map { day in
            (day: day.day, totalSleepMin: SleepDebt.creditedSleepMin(mainSleepMin: day.totalSleepMin,
                                                                   napSleepMin: naps[day.day] ?? 0))
        }
        for point in SleepDebt.debtSeries(series: credited, needHours: SleepModel.debtNeedMin(days: days) / 60,
                                          importedDebtMin: imported.compactMapValues(\.debtMin)) {
            result[point.day, default: NightReading()].values[.debt] = point.value
        }
        for day in days {
            var item = result[day.day] ?? NightReading()
            item.values[.score] = imported[day.day]?.performancePct ?? AnalyticsEngine.Rest.composite(daily: day)
            item.values[.duration] = day.totalSleepMin
            item.need = imported[day.day]?.needMin ?? need
            if let actual = day.totalSleepMin, let needed = item.need, needed > 0 {
                item.values[.versus] = min(100, actual / needed * 100)
            }
            item.values[.consistency] = imported[day.day]?.consistencyPct
            item.values[.efficiency] = day.efficiency.map { $0 <= 1 ? $0 * 100 : $0 }
            item.deep = day.deepMin
            item.rem = day.remMin
            if let deep = day.deepMin, let rem = day.remMin { item.values[.restorative] = deep + rem }
            result[day.day] = item
        }
        var recent: [CachedSleepSession] = []
        for group in groups.reversed() {
            let main = SleepView.mainNightGroup(group, habitualMidsleepSec: habitual)
            guard let first = main.min(by: { $0.effectiveStartTs < $1.effectiveStartTs }),
                  let end = main.map(\.endTs).max(), end > first.effectiveStartTs else { continue }
            let day = Repository.localDayKey(Date(timeIntervalSince1970: Double(end)))
            recent.append(first)
            if recent.count > 14 { recent.removeFirst() }
            var item = result[day] ?? NightReading()
            let onset = SleepModel.nightOnsetTs(main)
            guard end > onset else { continue }
            item.start = onset
            item.end = end
            item.values[.bed] = Double(end - onset) / 60
            if item.values[.consistency] == nil {
                item.values[.consistency] = SleepModel.consistencySeries(days: [], sleeps: recent, importedSleep: [:]).latest
            }
            result[day] = item
        }
        for signal in [SleepSignal.score, .consistency, .bed] {
            let series = await repo.exploreSeries(key: signal.rawValue, source: "my-whoop")
            guard !Task.isCancelled else { return }
            for point in series where point.value.isFinite {
                result[point.day, default: NightReading()].values[signal] = point.value
            }
        }
        guard !Task.isCancelled, request == requestID else { return }
        history = result
        loadedID = request
    }

    private func loadWeekStress() async {
        for date in week.reversed() {
            guard !Task.isCancelled else { return }
            let id = Repository.localDayKey(date)
            if let item = history[id], item.values[.stress] == nil, let bands = await item.withStress(repo: repo), !Task.isCancelled {
                history[id] = bands
            }
        }
    }
}

private enum SleepWindow: Int, CaseIterable, Identifiable {
    case week, month, halfYear
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .week: return String(localized: "Week")
        case .month: return String(localized: "Month")
        case .halfYear: return String(localized: "6 months")
        }
    }
    func dates(ending date: Date) -> [Date] {
        let cal = Calendar.current
        let last = cal.startOfDay(for: date)
        let next = cal.date(byAdding: .day, value: 1, to: last) ?? last
        let start = cal.date(byAdding: self == .week ? .day : .month,
                             value: self == .week ? -7 : self == .month ? -1 : -6, to: next) ?? last
        let count = cal.dateComponents([.day], from: start, to: next).day ?? 0
        return (0..<max(0, count)).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }
}

private struct SleepBars: View {
    let signal: SleepSignal
    let dates: [Date]
    let history: [String: NightReading]
    let selected: Int?

    var body: some View {
        let items = dates.map { history[Repository.localDayKey($0)] }
        let values = items.map { $0?.values[signal] }
        let targets = signal == .duration ? items.compactMap { $0?.need } : []
        let totals = items.map { item -> Double in
            let value = item?.values[signal] ?? 0
            if signal == .stress { return value + (item?.low ?? 0) + (item?.medium ?? 0) }
            return value
        }
        let floor: Double = signal.percent ? 100 : 1
        let ceiling = max(floor, (totals + targets).max() ?? 1)
        VStack(spacing: NoopMetrics.space1) {
            if dates.count == 7 {
                HStack(spacing: 0) {
                    ForEach(dates.indices, id: \.self) { i in
                        Text(signal.format(values[i])).font(StrandFont.captionNumber)
                            .lineLimit(1).minimumScaleFactor(0.55)
                            .foregroundStyle(i == selected ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            Canvas { context, size in
                let step = size.width / CGFloat(max(1, dates.count))
                let width = max(1, step * (dates.count > 35 ? 0.85 : 0.56))
                func height(_ value: Double) -> CGFloat { size.height * CGFloat(max(0, value) / ceiling) }
                for tick in 0...4 {
                    let rect = CGRect(x: 0, y: size.height * CGFloat(tick) / 4, width: size.width, height: 1)
                    context.fill(Path(rect), with: .color(StrandPalette.textSecondary.opacity(0.18)))
                }
                for i in dates.indices {
                    let x = (CGFloat(i) + 0.5) * step
                    if i == selected {
                        context.fill(Path(CGRect(x: x - max(1, step / 2), y: 0, width: max(2, step), height: size.height)),
                                     with: .color(StrandPalette.accent.opacity(0.22)))
                    }
                    guard let value = values[i] else { continue }
                    if signal == .stress, let low = items[i]?.low, let medium = items[i]?.medium {
                        var bottom = size.height
                        for (minutes, color) in [(low, StrandPalette.restColor), (medium, StrandPalette.recovery100), (value, StrandPalette.metricAmber)] {
                            let h = height(minutes)
                            bottom -= h
                            context.fill(Path(CGRect(x: x - width / 2, y: bottom, width: width, height: h)), with: .color(color))
                        }
                        continue
                    }
                    let h = max(2, height(value))
                    let rect = CGRect(x: x - width / 2, y: size.height - h, width: width, height: h)
                    let tint = signal == .restorative ? StrandPalette.metricPurple : StrandPalette.restColor
                    context.fill(Path(roundedRect: rect, cornerRadius: min(4, width / 2)), with: .color(tint))
                    if signal == .restorative, let deep = items[i]?.deep {
                        let cap = CGRect(x: rect.minX, y: rect.minY, width: width, height: height(deep))
                        context.fill(Path(cap), with: .color(StrandPalette.metricRose))
                    }
                    if signal == .duration, let target = items[i]?.need {
                        let y = size.height - height(target)
                        let line = CGRect(x: rect.minX, y: max(0, y - 1), width: width, height: 3)
                        context.fill(Path(line), with: .color(StrandPalette.recovery100))
                    }
                }
            }
            HStack(spacing: 0) {
                if dates.count == 7 {
                    ForEach(dates, id: \.self) { day in
                        VStack(spacing: NoopMetrics.spaceHalf) {
                            Text(day, format: .dateTime.weekday(.abbreviated)).lineLimit(1).minimumScaleFactor(0.6)
                            Text(day, format: .dateTime.day()).monospacedDigit()
                        }.frame(maxWidth: .infinity)
                    }
                } else if let start = dates.first, let end = dates.last {
                    Text(start, format: .dateTime.day().month(.abbreviated))
                    Spacer()
                    Text(end, format: .dateTime.day().month(.abbreviated))
                }
            }.font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }
}

private struct SleepPeriodView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var signal: SleepSignal
    @State private var window = SleepWindow.week
    @State private var page = 0
    @State private var selected: Int?
    let anchor: Date
    @EnvironmentObject private var repo: Repository
    @State private var history: [String: NightReading]
    @State private var scanning = false

    init(initial: SleepSignal, anchor: Date, history: [String: NightReading]) {
        _signal = State(initialValue: initial)
        self.anchor = anchor
        _history = State(initialValue: history)
    }

    private func boundary(_ index: Int) -> Date {
        let cal = Calendar.current
        let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: anchor)) ?? anchor
        switch window {
        case .week: return cal.date(byAdding: .day, value: -7 * index, to: next) ?? next
        case .month, .halfYear:
            return cal.date(byAdding: .month, value: -index * (window == .month ? 1 : 6), to: next) ?? next
        }
    }

    private func period(_ index: Int) -> [Date] {
        let cal = Calendar.current
        let start = boundary(index + 1)
        let count = cal.dateComponents([.day], from: start, to: boundary(index)).day ?? 0
        return (0..<max(0, count)).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private func readings(_ dates: [Date]) -> [Double] {
        dates.compactMap { history[Repository.localDayKey($0)]?.values[signal] }
    }

    private func selectDay(_ x: CGFloat, width: CGFloat, count: Int) {
        guard width > 0, count > 0 else { return }
        selected = max(0, min(count - 1, Int(x / width * CGFloat(count))))
    }

    private func caption(_ dates: [Date]) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(AppLanguage.activeLocale)
        return [dates.first, dates.last].compactMap { $0?.formatted(style) }.joined(separator: " – ")
    }

    var body: some View {
        let dates = period(page)
        let values = readings(dates)
        let average = SleepModel.mean(values)
        let previous = SleepModel.mean(readings(period(page + 1)))
        let index = selected.flatMap { dates.indices.contains($0) ? $0 : nil }
        let item = index.flatMap { history[Repository.localDayKey(dates[$0])] }
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                Picker("Sleep", selection: $signal) {
                    ForEach(SleepSignal.allCases) { Text($0.name).tag($0) }
                }.pickerStyle(.menu)
                Picker("Trends", selection: $window) {
                    ForEach(SleepWindow.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Button { page += 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        .disabled((history.keys.min() ?? "") >= Repository.localDayKey(boundary(page + 1)))
                    Spacer()
                    Text(caption(dates)).font(StrandFont.subhead).minimumScaleFactor(0.7)
                    Spacer()
                    Button { page -= 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .disabled(page == 0)
                }
                if let index {
                    Text(dates[index], format: .dateTime.weekday(.wide).day().month(.wide).year())
                    Text(signal.format(item?.values[signal])).font(StrandFont.rounded(40)).monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : StrandMotion.interactive, value: index)
                    if let detail = item?.detail(signal) { Text(detail).font(StrandFont.caption) }
                    Button("Average") { selected = nil }
                } else {
                    Text("Average").font(StrandFont.caption)
                    Text(signal.format(average)).font(StrandFont.rounded(40)).monospacedDigit()
                }
                if index == nil, !scanning, let average, let previous {
                    let delta = average.rounded() - previous.rounded()
                    let prefix = delta > 0 ? "+" : delta < 0 ? "−" : ""
                    let diff = signal.percent ? "\(Int(abs(delta))) p.p." : signal.format(abs(delta))
                    Text(verbatim: caption(period(page + 1)) + "  ·  " + signal.format(previous) + "  (" + prefix + diff + ")")
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                }
                if signal == .stress {
                    let method = "Baevsky SI · 5 min · ↓ <50 · ≈ 50–150 · ↑ >150"
                    Text(verbatim: method)
                        .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    if scanning { ProgressView() }
                }
                if values.isEmpty && !scanning {
                    Text(signal == .stress ? String(localized: "No overnight stress readings") : String(localized: "No data"))
                } else if !values.isEmpty {
                    GeometryReader { geo in
                        SleepBars(signal: signal, dates: dates, history: history, selected: index)
                            .contentShape(Rectangle())
                            .onTapGesture(coordinateSpace: .local) { point in
                                selectDay(point.x, width: geo.size.width, count: dates.count)
                            }
                            .simultaneousGesture(DragGesture(minimumDistance: NoopMetrics.space2).onChanged { drag in
                                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                                selectDay(drag.location.x, width: geo.size.width, count: dates.count)
                            })
                    }.frame(height: 215)
                    HStack {
                        Button { selected = max(0, (index ?? dates.count) - 1) } label: {
                            Image(systemName: "chevron.left.circle").frame(width: 44, height: 44)
                        }.disabled(index == 0).accessibilityLabel("Previous day")
                        Spacer()
                        Text(verbatim: "\(values.count) / \(dates.count)").monospacedDigit()
                        Spacer()
                        Button { selected = min(dates.count - 1, (index ?? -1) + 1) } label: {
                            Image(systemName: "chevron.right.circle").frame(width: 44, height: 44)
                        }.disabled(index == dates.count - 1).accessibilityLabel("Next day")
                    }
                    if signal == .score { SleepScoreDistribution(values: values) }
                    if signal == .duration {
                        Label("Sleep Need", systemImage: "minus").foregroundStyle(StrandPalette.recovery100)
                    }
                    if signal == .restorative {
                        Label("Deep", systemImage: "square.fill").foregroundStyle(StrandPalette.metricRose)
                        Label("REM", systemImage: "square.fill").foregroundStyle(StrandPalette.metricPurple)
                    }
                }
            }.padding(NoopMetrics.space4)
        }
        .task(id: "\(signal.id)|\(window.id)|\(page)") {
            scanning = signal == .stress
            guard scanning else { return }
            var result = history
            for date in (period(page) + period(page + 1)).reversed() {
                guard !Task.isCancelled else { return }
                let id = Repository.localDayKey(date)
                if let item = result[id], item.values[.stress] == nil, let bands = await item.withStress(repo: repo) {
                    result[id] = bands
                }
            }
            guard !Task.isCancelled else { return }
            history = result
            scanning = false
        }
        .navigationTitle(signal.name).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { dismiss() } }
        .onChange(of: window) { _, _ in selected = nil; page = 0 }
        .onChange(of: page) { _, _ in selected = nil }
        .onChange(of: signal) { _, _ in selected = nil }
    }
}

/// Use the same rounded percentage as the label. A night shown as 85%
/// belongs to the middle band, even when the raw value is 85.3.
private struct SleepScoreDistribution: View {
    let values: [Double]

    var body: some View {
        let scores = values.map { $0.rounded() }
        let high = scores.filter { $0 > 85 }.count
        let low = scores.filter { $0 < 70 }.count
        let counts = [high, scores.count - high - low, low]
        let labels = ["> 85%", "70–85%", "< 70%"]
        let colors = [StrandPalette.recovery100, StrandPalette.textSecondary, StrandPalette.metricAmber]
        VStack(spacing: NoopMetrics.space2) {
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    ForEach(counts.indices, id: \.self) { i in
                        colors[i].frame(width: geometry.size.width * CGFloat(counts[i]) / CGFloat(max(1, scores.count)))
                    }
                }
            }.frame(height: NoopMetrics.indicatorTrackHeight).clipShape(Capsule())
            ForEach(counts.indices, id: \.self) { i in
                HStack {
                    Image(systemName: "square.fill").foregroundStyle(colors[i])
                    Text(verbatim: labels[i])
                    Spacer()
                    Text(counts[i], format: .number).monospacedDigit().bold()
                }.font(StrandFont.subhead)
            }
        }
        .padding(NoopMetrics.cardPadding)
        .background(NoopPanelSurface())
    }
}
