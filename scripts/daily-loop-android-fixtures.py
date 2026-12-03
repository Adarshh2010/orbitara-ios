#!/usr/bin/env python3
"""Run the current Android planning/sampling functions with fake platform/content inputs."""
import base64
import hashlib
import json
import pathlib
import random
import re
import sys

repo = pathlib.Path(__file__).resolve().parents[1]
android = repo.parent / 'Astrology 2'
source_dir = android / 'app/src/main/java/com/orbitara/astrology/notifications'
loop = (source_dir / 'DailyLoop.kt').read_text()
signals = (source_dir / 'NotificationSignals.kt').read_text()
prefs = (source_dir / 'NotificationPreferenceManager.kt').read_text()


from kotlin_fixture_tools import source_block as block, compile_and_run


beat_source = block(loop, 'enum class LoopBeat(')
beats = re.findall(r'^    ([A-Z_]+)\(NotificationCategory\.', beat_source, re.M)
assert len(beats) == 17, 'Review changed Android beat catalogue'
category_names = sorted(set(re.findall(r'NotificationCategory\.([A-Z_]+)', beat_source)))
channel_names = sorted(set(re.findall(r'NotificationChannels\.([A-Z_]+)', beat_source)))
functions = '\n'.join(block(loop, name) for name in [
    'fun budget(', 'fun dailyCap(', 'private fun buildPlan(', 'private fun slotTimes('])
coerce = next(line.strip() for line in loop.splitlines() if line.strip().startswith('private fun LocalTime.coerceIn('))
pool = re.search(r'private val EveningPool = listOf\([\s\S]*?\n    \)', loop).group(0)
cap = re.search(r'const val MAX_PER_DAY = (\d+)', loop).group(0)
random_functions = '\n'.join(block(signals, name) for name in ['fun sampleBeat(', 'private fun betaSample(', 'private fun gammaSample('])
frequency_source = block(prefs, 'enum class NotificationFrequencyMode')

stub = r'''
import java.time.LocalDate
import java.time.LocalTime
import java.util.Base64
import java.io.File

__BEAT_ENUM__
__FREQUENCY_ENUM__
enum class NotificationCategory { __CATEGORIES__ }
object NotificationChannels { __CHANNELS__ }
data class Context(val name: String?, val away: Int, val frequency: NotificationFrequencyMode,
    val eligible: Int, val flags: Int, val streak: Int, val yesterday: Int,
    val morning: Int, val evening: Int, val learnedMorning: Int?, val learnedEvening: Int?,
    val stats: List<Pair<Int, Int>>, val pinnedMorning: Boolean, val pinnedEvening: Boolean)
class FakePrefs(val context: Context) {
    fun getString(key: String, fallback: String): String = LoopBeat.entries.filter { context.yesterday and (1 shl it.ordinal) != 0 }.joinToString(",") { it.name }
    fun getInt(key: String, fallback: Int): Int {
        val beat = LoopBeat.entries.firstOrNull { key.endsWith("_${it.name}") } ?: return fallback
        return if (key.startsWith("sent_")) context.stats[beat.ordinal].first else context.stats[beat.ordinal].second
    }
    fun edit() = this
    fun putString(key: String, value: String) = this
    fun apply() {}
}
object NotificationPreferenceManager {
    fun getFrequencyMode(context: Context) = context.frequency
    fun getMorningHour(context: Context) = context.morning / 60
    fun getMorningMinute(context: Context) = context.morning % 60
    fun hasMorningTime(context: Context) = context.pinnedMorning
    fun getEveningHour(context: Context) = context.evening / 60
    fun getEveningMinute(context: Context) = context.evening % 60
    fun hasEveningTime(context: Context) = context.pinnedEvening
    fun isCategoryEnabled(context: Context, category: NotificationCategory) = true
}
object NotificationSignals {
    private fun prefs(context: Context) = FakePrefs(context)
    fun daysSinceLastOpen(context: Context) = context.away
    fun typicalOpenHour(context: Context, range: IntRange) = if (range.first == 6) context.learnedMorning else context.learnedEvening
    __SAMPLING__
}
object LoopCopy {
    data class Line(val title: String = "fixture", val body: String = "fixture", val ask: String? = null)
    class Facts(val context: Context) {
        val firstName = context.name
        val daysAway = context.away
        val person = if (context.flags and 1 != 0) "fixture person" else null
        val openLoop = if (context.flags and 2 != 0) "fixture question" else null
        val recentQuestion = if (context.flags and 4 != 0) "fixture question" else null
        val eventToday = if (context.flags and 8 != 0) "fixture event" else null
        val eventTomorrow = if (context.flags and 16 != 0) "fixture event" else null
        val tension = if (context.flags and 32 != 0) "fixture tension" else null
        val streak = context.streak
    }
    fun isWeekAheadDay(date: LocalDate) = date.dayOfWeek == java.time.DayOfWeek.SUNDAY
    fun lines(beat: LoopBeat, facts: Facts): List<Line> = if (facts.context.eligible and (1 shl beat.ordinal) != 0) listOf(Line()) else emptyList()
}
object Uri { fun encode(text: String) = text }
object DailyLoop {
    __CAP__
    private const val KEY_YESTERDAY_BEATS = "yesterday_beats"
    private fun prefs(context: Context) = FakePrefs(context)
    data class Item(val beat: LoopBeat, val hour: Int, val minute: Int, val title: String, val body: String, val link: String, val source: String)
    data class Plan(val date: LocalDate, val items: List<Item>)
    private fun gatherFacts(context: Context, date: LocalDate) = LoopCopy.Facts(context)
    private fun keepsJournal(context: Context, streak: Int) = streak >= 3 || context.flags and 64 != 0
    private fun chooseLine(context: Context, beat: LoopBeat, facts: LoopCopy.Facts) = LoopCopy.Line()
    private fun linkFor(beat: LoopBeat, facts: LoopCopy.Facts) = "orbitara://fixture"
    private data class SlotTimes(val morning: LocalTime, val midday: LocalTime, val afternoon: LocalTime, val evening: LocalTime, val night: LocalTime)
    __POOL__
    __COERCE__
    __FUNCTIONS__
    fun fixture(context: Context, date: LocalDate) = buildPlan(context, date)
}
fun main(args: Array<String>) {
    println("BEATS\t" + LoopBeat.entries.joinToString(",") { it.name })
    File(args[0]).forEachLine { line ->
        val p = line.split('\t')
        val name = if (p[4] == "-") null else String(Base64.getDecoder().decode(p[4]), Charsets.UTF_8)
        val context = Context(name, p[6].toInt(), NotificationFrequencyMode.valueOf(p[5]), p[7].toInt(), p[8].toInt(), p[9].toInt(), p[10].toInt(),
            p[11].toInt(), p[12].toInt(), p[13].toInt().takeIf { it >= 0 }, p[14].toInt().takeIf { it >= 0 },
            p[15].split(',').map { val a = it.split(':'); a[0].toInt() to a[1].toInt() },
            p[16] == "1", p[17] == "1")
        com.orbitara.astrology.data.RemoteAppConfig.tarotEnabled = context.flags and 128 != 0
        val plan = DailyLoop.fixture(context, LocalDate.of(p[1].toInt(), p[2].toInt(), p[3].toInt()))
        println(p[0] + "\t" + plan.items.joinToString(",") { "${it.beat.name}:${it.hour * 60 + it.minute}" })
    }
}
'''
replacements = {'BEAT_ENUM': beat_source, 'FREQUENCY_ENUM': frequency_source,
                'CATEGORIES': ','.join(category_names),
                'CHANNELS': ';'.join(f'const val {n} = "fixture"' for n in channel_names),
                'SAMPLING': random_functions, 'CAP': cap, 'POOL': pool, 'COERCE': coerce, 'FUNCTIONS': functions}
for key, value in replacements.items():
    stub = stub.replace('__' + key + '__', value)
assert '__' not in stub

# Fakes span masks, inactivity boundaries, learned/custom times, all frequencies, different
# posteriors, names with non-ASCII UTF-16, Sunday and leap/year boundaries. No real identity.
rng = random.Random(20261108)
cases, rows = [], []
import datetime
for index in range(1600):
    date = datetime.date(2024, 1, 1) + datetime.timedelta(days=rng.randrange(1826))
    name = [None, 'Asha', 'Zoë', '李安', 'A😀', ''][index % 6]
    frequency = ['ALL', 'PERSONALIZED_ONLY', 'MINIMAL', 'OFF'][index % 4]
    away = [0, 1, 2, 3, 6, 7, 13, 14, 15, 30][index % 10]
    mask = (1 << 16) - 1 if index % 3 == 0 else rng.randrange(1 << 16)
    flags = rng.randrange(256)
    streak = [0, 1, 2, 3, 40][index % 5]
    yesterday = rng.randrange(1 << 16)
    morning = [480, 0, 360, 415, 645, 1380][index % 6]
    evening = [1080, 1000, 1140, 1160, 1439][index % 5]
    learned_m = [None, 6, 7, 9, 11][index % 5]
    learned_e = [None, 17, 18, 20, 21][index % 5]
    pinned_m = morning != 480 or index % 7 == 0
    pinned_e = evening != 1080 or index % 7 == 0
    stats = []
    for _ in beats:
        sent = rng.randrange(80)
        stats.append([sent, rng.randrange(sent + 1)])
    item = dict(id=index, year=date.year, month=date.month, day=date.day, name=name, frequency=frequency,
                away=away, eligible=mask, flags=flags, streak=streak, yesterday=yesterday,
                morning=morning, evening=evening, learnedMorning=learned_m, learnedEvening=learned_e,
                pinnedMorning=pinned_m, pinnedEvening=pinned_e, stats=stats)
    cases.append(item)
    fields = [index, date.year, date.month, date.day, '-' if name is None else base64.b64encode(name.encode()).decode(),
              frequency, away, mask, flags, streak, yesterday, morning, evening,
              -1 if learned_m is None else learned_m, -1 if learned_e is None else learned_e,
              ','.join(f'{s}:{o}' for s, o in stats), int(pinned_m), int(pinned_e)]
    rows.append('\t'.join(map(str, fields)))

output = compile_and_run({'Fixture.kt': stub, 'Remote.kt': 'package com.orbitara.astrology.data\nobject RemoteAppConfig { var tarotEnabled = true; fun isEnabled(key: String) = tarotEnabled }'},
                         'FixtureKt', '\n'.join(rows) + '\n')
lines = output.splitlines()
assert lines[0].split('\t')[1].split(',') == beats
for line in lines[1:]:
    index, plan = line.split('\t')
    cases[int(index)]['expected'] = [dict(beat=part.split(':')[0], minute=int(part.split(':')[1])) for part in plan.split(',') if part]
assert len(lines) == len(cases) + 1
result = dict(beats=beats, cases=cases, androidSourceSHA256=hashlib.sha256((loop + signals).encode()).hexdigest())
pathlib.Path(sys.argv[1]).write_text(json.dumps(result, ensure_ascii=False))
print(f'Generated {len(cases)} fixtures from current Android planning and beta/gamma sampling functions with fake platform/content inputs.')
