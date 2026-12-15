import SwiftUI

enum PlannerSpan:String,CaseIterable {
    case day = "Day", week = "Week", month = "Month"
    var unit: Calendar.Component { switch self { case .day:return .day; case .week:return .weekOfYear; case .month:return .month } }
    func dates(around date:Date,calendar:Calendar = .current) -> [Date] {
        guard let period = calendar.dateInterval(of:unit,for:date) else { return [] }
        let start = self == .month ? calendar.dateInterval(of:.weekOfYear,for:period.start)?.start ?? period.start : period.start
        return (0..<(self == .month ? 42 : self == .week ? 7 : 1)).compactMap { calendar.date(byAdding:.day,value:$0,to:start) }
    }
    static func proposed(_ day:Date,existing:Date?,calendar:Calendar = .current) -> Date? {
        let hour = existing.map { calendar.component(.hour,from:$0) } ?? 9
        let minute = existing.map { calendar.component(.minute,from:$0) } ?? 0
        guard let time = calendar.date(bySettingHour:hour,minute:minute,second:0,of:day),calendar.isDate(time,inSameDayAs:day) else { return nil }
        return time
    }
}

struct EditorialCalendar:View {
    @Bindable var state:AppState
    @State private var day = Date()
    @State private var span:PlannerSpan = .month
    @State private var highlight:Date?
    private var p:EditorialPalette { state.palette }
    private var scheduled:[ArticleDraft] { state.activeSiteDrafts.filter { $0.status == .scheduled }.sorted { ($0.scheduledDate ?? .distantFuture) < ($1.scheduledDate ?? .distantFuture) } }
    private var unplanned:[ArticleDraft] { state.activeSiteDrafts.filter { [.localDraft,.wpDraft,.aiDraft,.pendingReview].contains($0.status) } }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button { move(-1) } label:{ Image(systemName:"chevron.left") }.accessibilityLabel("Previous period")
                Button("Today") { day = Date() }
                Button { move(1) } label:{ Image(systemName:"chevron.right") }.accessibilityLabel("Next period")
                Text(day,format:.dateTime.month(.wide).year()).font(.system(size:21,weight:.semibold,design:.serif))
                Spacer()
                Picker("Period",selection:$span) {
                    ForEach(PlannerSpan.allCases,id:\.self) { Text($0.rawValue) }
                }.pickerStyle(.segmented).labelsHidden().frame(width:210)
            }
            Text("Drag a story to a day to review its schedule. Changes stay local until you confirm in WordPress review.").font(.callout).foregroundStyle(p.inkSecondary)
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(unplanned) { item in
                        Menu {
                            Button("Plan for selected day") { plan(item,day) }
                            Button("Open story") { state.openStory(item) }
                        } label: { Label(item.title.isEmpty ? "Untitled story" : item.title,systemImage:"doc").lineLimit(1) }
                            .frame(width:166).draggable(item.id.uuidString)
                    }
                }
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:span == .day ? 1 : 7),spacing:4) {
                ForEach(span.dates(around:day),id:\.self) { date in cell(date) }
            }
            Text("Scheduled · " + TimeZone.current.identifier).font(.headline)
            ForEach(scheduled) { item in
                HStack {
                    Text(item.scheduledDate?.formatted() ?? "No date").foregroundStyle(p.inkSecondary)
                    Button(item.title) { state.openStory(item) }.buttonStyle(.link)
                    Spacer()
                    Button("Reschedule…") { plan(item,day) }
                }.draggable(item.id.uuidString)
            }
        }.tint(p.accent)
    }
    func move(_ amount:Int) { day = Calendar.current.date(byAdding:span.unit,value:amount,to:day) ?? day }
    func cell(_ date:Date) -> some View {
        let cal = Calendar.current
        let items = scheduled.filter { cal.isDate($0.scheduledDate ?? .distantPast,inSameDayAs:date) }
        let selected = cal.isDate(date,inSameDayAs:day)
        return VStack(alignment:.leading,spacing:5) {
            Button { day = date } label: {
                Text(date,format:.dateTime.weekday(.abbreviated).day()).font(.system(size:12,weight:.medium)).frame(maxWidth:.infinity,alignment:.leading)
            }.buttonStyle(.plain)
            ForEach(items) { story in
                Button { state.openStory(story) } label: {
                    Text((story.scheduledDate?.formatted(date:.omitted,time:.shortened) ?? "") + "  " + story.title)
                        .lineLimit(2).font(.system(size:11.5,weight:.medium)).multilineTextAlignment(.leading)
                        .foregroundStyle(p.sage).padding(4).background(p.sage.opacity(0.1),in:RoundedRectangle(cornerRadius:5))
                }.buttonStyle(.plain).draggable(story.id.uuidString)
            }
        }.padding(7).frame(maxWidth:.infinity,minHeight:span == .month ? 63 : 170,alignment:.topLeading)
            .background(selected || highlight == date ? p.accentSoft : p.listBg,in:RoundedRectangle(cornerRadius:6))
            .opacity(span == .month && !cal.isDate(day,equalTo:date,toGranularity:.month) ? 0.55 : 1)
            .contentShape(Rectangle()).onTapGesture { day = date }
            .dropDestination(for:String.self) { ids,_ in
                guard let raw = ids.first,let id = UUID(uuidString:raw),let item = (unplanned + scheduled).first(where:{$0.id == id}) else { return false }
                plan(item,date); return true
            } isTargeted: { highlight = $0 ? date : nil }
    }
    func plan(_ draft:ArticleDraft,_ day:Date) {
        guard var time = PlannerSpan.proposed(day,existing:draft.scheduledDate) else { return }
        if time <= Date() && Calendar.current.isDateInToday(day) { time = Date().addingTimeInterval(3600) }
        guard time > Date() else { state.errorToast = "Choose a future date."; return }
        state.openStory(draft)
        state.plannedDate = time; state.plannedID = draft.id
        Task { @MainActor in
            try? await Task.sleep(for:.milliseconds(350))
            if state.selectedDraftId == draft.id { state.showPublishSheet = true }
            else { state.plannedDate = nil; state.plannedID = nil }
        }
    }
}
