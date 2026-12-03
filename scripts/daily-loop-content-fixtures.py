#!/usr/bin/env python3
"""Compile the actual Android LoopCopy against explicit fake shared-content records."""
import base64
import datetime
import hashlib
import json
import pathlib
import re
import random
import sys
from kotlin_fixture_tools import source_block, compile_and_run

repo = pathlib.Path(__file__).resolve().parents[1]
root = repo.parent / 'Astrology 2/app/src/main/java/com/orbitara/astrology'
copy = (root / 'notifications/LoopCopy.kt').read_text()
signals = (root / 'notifications/NotificationSignals.kt').read_text()
loop = (root / 'notifications/DailyLoop.kt').read_text()
lucky = (root / 'data/LuckyWhy.kt').read_text()
beat = source_block(loop, 'enum class LoopBeat(')
beats = re.findall(r'^    ([A-Z_]+)\(NotificationCategory\.', beat, re.M)
categories = sorted(set(re.findall(r'NotificationCategory\.([A-Z_]+)', beat)))
channels = sorted(set(re.findall(r'NotificationChannels\.([A-Z_]+)', beat)))
assert len(beats) == 17
sensitive = next(line.strip() for line in signals.splitlines() if line.strip().startswith('private val SENSITIVE ='))
sensitive_fun = source_block(signals, 'fun isSensitive(')
lord_fun = source_block(lucky, 'fun lordOf(')
lord_data = next(line.strip() for line in lucky.splitlines() if line.strip().startswith('data class DayLord('))
route_fun = source_block(loop, 'private fun linkFor(').replace('private fun linkFor(', 'fun linkFor(', 1)

stubs = '''package com.orbitara.astrology.notifications
__BEAT__
enum class NotificationCategory { __CATEGORIES__ }
object NotificationChannels { __CHANNELS__ }
object NotificationSignals {
 data class AskedQuestion(val text: String, val category: String, val atMs: Long = 0)
 __SENSITIVE__
 __SENSITIVE_FUN__
}
'''
for key,value in dict(BEAT=beat,CATEGORIES=','.join(categories),CHANNELS=';'.join(f'const val {c} = "fixture"' for c in channels),SENSITIVE=sensitive,SENSITIVE_FUN=sensitive_fun).items():
    stubs = stubs.replace('__'+key+'__', value)
core = '''package com.orbitara.astrology.data
import java.time.LocalDate
import java.time.DayOfWeek
object CosmicEventsRepository { data class CelestialEvent(val id: String, val title: String, val subtitle: String, val impact: String) }
object LuckyWhy {
 __LORD_DATA__
 __LORD_FUN__
}
object SignReadings {
 enum class Point(val label: String) { SUN("Sun"), MOON("Moon"), RISING("Rising") }
 data class Reading(val inLife: List<String>)
 fun of(point: Point, sign: String): Reading? {
  val signs = listOf("Aries","Taurus","Gemini","Cancer","Leo","Virgo","Libra","Scorpio","Sagittarius","Capricorn","Aquarius","Pisces")
  val s = signs.firstOrNull { it.equals(sign.trim(), ignoreCase = true) } ?: return null
  return Reading((0..2).map { "${point.label} in $s moment $it." })
 }
}
'''.replace('__LORD_DATA__',lord_data).replace('__LORD_FUN__',lord_fun)
reads = '''package com.orbitara.astrology.data.readables
class Readable(val id: String, val shortName: String, val minutes: Int, val kind: Kind, val quote: Quote?) {
 enum class Kind { PLANET, SIGN }
 class Quote(val text: String)
}
object Readables {
 var available = true
 var withQuote = true
 fun signId(sign: String): String? = sign.lowercase().takeIf { it in listOf("aries","taurus","gemini","cancer","leo","virgo","libra","scorpio","sagittarius","capricorn","aquarius","pisces") }?.let { "sign_$it" }
 fun get(id: String): Readable? {
  if (!available) return null
  return Readable(id, id.substringAfter('_').replaceFirstChar { it.uppercase() }, 7,
   if (id.startsWith("planet_")) Readable.Kind.PLANET else Readable.Kind.SIGN,
   if (withQuote) Readable.Quote("A fixture quotation with real words.") else null)
 }
}
'''
main = r'''package com.orbitara.astrology.notifications
import java.io.File
import java.time.LocalDate
import java.util.Base64
import com.orbitara.astrology.data.CosmicEventsRepository.CelestialEvent
import com.orbitara.astrology.data.readables.Readables
fun enc(s: String?) = if (s == null) "-" else Base64.getEncoder().encodeToString(s.toByteArray(Charsets.UTF_8))
fun dec(s: String): String? = if (s == "-") null else String(Base64.getDecoder().decode(s), Charsets.UTF_8)
fun main(args: Array<String>) {
 File(args[0]).forEachLine { line ->
  val p = line.split('\t')
  fun v(n: Int) = dec(p[n])
  val date = LocalDate.parse(p[1]); val flags = p[8].toInt()
  val event = CelestialEvent("fixture_event", "A real sky event", "The event subtitle...", "First sentence. More detail follows here.")
  val f = LoopCopy.Facts(date, v(2), v(3), v(4), flags and 1 != 0, v(5), p[6].toInt(), v(7), false,
   v(9)?.let { NotificationSignals.AskedQuestion(it, v(10) ?: "General") }, v(11),
   event.takeIf { flags and 2 != 0 }, event.copy(id="fixture_tomorrow").takeIf { flags and 4 != 0 },
   p[12].toInt(), flags and 8 != 0, v(13), v(14), p[15].toInt().takeIf { it != -1 }, v(16), v(17), v(18), v(19), v(20))
  Readables.available = flags and 16 != 0; Readables.withQuote = flags and 32 != 0
  val readable = LoopCopy.readFor(f)
  println("R\t${p[0]}\t" + if(readable == null) "-" else listOf(enc(readable.id),enc(readable.shortName),readable.minutes.toString(),readable.kind.name,enc(readable.quote?.text)).joinToString("\t"))
  for (beat in LoopBeat.entries) {
   val lines = LoopCopy.lines(beat, f)
   println("P\t${p[0]}\t${beat.name}\t" + enc(LoopCopy.prefill(beat,f)))
   lines.forEach { l ->
    val route = l.ask?.let { "orbitara://ask?prefill=" + Uri.encode(it) } ?: RouteOracle.linkFor(beat,f)
    println(listOf("L",p[0],beat.name,enc(l.title),enc(l.body),enc(l.ask),LoopCopy.acceptable(l.title,l.body).toString(),enc(route)).joinToString("\t"))
   }
  }
 }
}
'''

def enc(value):
    return '-' if value is None else base64.b64encode(value.encode()).decode()
def dec(value):
    return None if value == '-' else base64.b64decode(value).decode()

cases=[]; rows=[]
rng=random.Random(20261108)
def pick(values): return rng.choice(values)
for index in range(256):
    date = datetime.date(2024,1,1) + datetime.timedelta(days=index * 5 // 2)
    name = pick([None,'Asha','Zoë','李安'])
    sign = pick([None,'Aries','Libra','Pisces'])
    moon = pick([None,'Aries','Taurus','Gemini','Cancer','Leo','Virgo','Libra','Scorpio','Sagittarius','Capricorn','Aquarius','Pisces'])
    person = pick([None,'PRIVATE_PERSON'])
    streak = pick([0,1,2,6,13,20,29,49,74,99,149,199,364])
    headline = pick([None,'A clear reading for your day','  A reading with space  ','x'*91])
    flags = rng.randrange(64)
    question = pick([None,'PRIVATE_WORDS about tomorrow and the person on my mind','A private health question','My SEX question','word, '*40,'x'*69+' abc def ghi jkl mno pqr stu'])
    category = pick(['General','Love','Health','Intimacy'])
    open_question = pick([None,'An open PRIVATE_WORDS question','My pregnancy question','A useful follow-up to consider','word '*50])
    away = pick([0,2,3,14,30])
    curiosity = pick([None,'When will I buy my own house?','word '*30])
    color = pick([None,'amber','  blue  ',''])
    number = pick([None,1,9,0,10])
    practice = pick([None,'Write one kind line today.','Too few','p'*110,'p'*111])
    sun = pick([None,'Aries','  libra  ','Unknown'])
    big_moon = pick([None,'Cancer','Pisces'])
    rising = pick([None,'Virgo'])
    tension = pick([None,'A tense sky. Take your time today.','  '])
    case=dict(id=index,date=str(date),name=name,sign=sign,moon=moon,person=person,streak=streak,headline=headline,flags=flags,
              question=question,category=category,openQuestion=open_question,away=away,curiosity=curiosity,color=color,
              number=number,practice=practice,sun=sun,bigMoon=big_moon,rising=rising,tension=tension,
              lines={b:[] for b in beats},prefills={})
    cases.append(case)
    rows.append('\t'.join(map(str,[index,date,enc(name),enc(sign),enc(moon),enc(person),streak,enc(headline),flags,
                                  enc(question),enc(category),enc(open_question),away,enc(curiosity),enc(color),-1 if number is None else number,
                                  enc(practice),enc(sun),enc(big_moon),enc(rising),enc(tension)])))
routes = 'package com.orbitara.astrology.notifications\nobject Uri { fun encode(s: String) = java.net.URLEncoder.encode(s, Charsets.UTF_8).replace("+", "%20") }\ninternal object RouteOracle {\n'+route_fun+'\n}'
assert len({datetime.date.fromisoformat(c['date']).weekday() for c in cases}) == 7
output=compile_and_run({'LoopCopy.kt':copy,'Stubs.kt':stubs,'Core.kt':core,'Reads.kt':reads,'Routes.kt':routes,'Fixture.kt':main},
                       'com.orbitara.astrology.notifications.FixtureKt','\n'.join(rows)+'\n')
for line in output.splitlines():
    p=line.split('\t'); case=cases[int(p[1])]
    if p[0]=='R':
        case['read']=None if p[2]=='-' else dict(id=dec(p[2]),shortName=dec(p[3]),minutes=int(p[4]),planet=p[5]=='PLANET',quote=dec(p[6]))
    elif p[0]=='P': case['prefills'][p[2]]=dec(p[3])
    elif p[0]=='L': case['lines'][p[2]].append(dict(title=dec(p[3]),body=dec(p[4]),ask=dec(p[5]),acceptable=p[6]=='true',route=dec(p[7])))
    else: raise ValueError(line)
assert all(len(c['prefills'])==len(beats) and 'read' in c for c in cases)
pathlib.Path(sys.argv[1]).write_text(json.dumps(dict(beats=beats,cases=cases,sourceSHA256=hashlib.sha256((copy+signals+lucky+loop).encode()).hexdigest()),ensure_ascii=False))
print(f'Generated {len(cases)*len(beats)} copy/prefill cases from the complete current Android LoopCopy with fake event/article/sign records.')
