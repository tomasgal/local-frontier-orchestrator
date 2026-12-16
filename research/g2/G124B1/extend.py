"""Append-only synthetic exchanges about unrelated equipment checks. No label input."""
import json
import random
from pathlib import Path

SERIES = {
'P10':[
 ('tiling crew','mortar mixing bench','mixing temperature in C',[18,20,19,21,20,22]),
 ('site engineer','dust extraction inlet','differential pressure in Pa',[88,86,93,90,91,89]),
 ('foreman','curing enclosure','relative humidity in percent',[60,63,59,61,65,58])],
'P11':[
 ('sound crew','empty auditorium','ambient sound level in dBA',[31,33,28,30,29,34]),
 ('piano technician','instrument storage closet','relative humidity in percent',[48,46,49,47,45,48]),
 ('lighting crew','stage dimmer rack','heat sink temperature in C',[34,37,35,38,33,36])],
'P12':[
 ('workshop lead','mosaic bonding table','surface temperature in C',[21,20,21,22,23,22]),
 ('finisher','polishing loop','coolant flow in L/min',[12,14,13,13,12,15]),
 ('conservator','grout test cabinet','relative humidity in percent',[51,50,53,55,49,54])],
'P13':[
 ('lab technician','optical bench base','vibration amplitude in micrometres',[11,12,10,13,15,12]),
 ('camera operator','camera cooling loop','return temperature in C',[18,17,20,21,18,19]),
 ('facilities team','darkroom ventilation','air speed in cm/s',[45,43,48,42,44,41])],
'P14':[
 ('orchard crew','drip irrigation manifold','supply pressure in kPa',[94,97,96,98,93,95]),
 ('packing crew','fruit conveyor drive','shaft speed in rpm',[75,78,81,80,79,77]),
 ('grower','pear storage room','relative humidity in percent',[84,85,87,86,88,89])],
'P15':[
 ('model maker','printer build plate','surface temperature in C',[62,60,61,59,63,60]),
 ('studio assistant','resin extraction hood','inlet velocity in cm/s',[45,42,46,49,44,43]),
 ('photographer','turntable lighting rig','illuminance in lux',[91,87,94,89,95,90])]
}


def extend():
    rng=random.Random(124011)
    records=[]
    for tid,series in SERIES.items():
        for i,(team,device,measure,baseline) in enumerate(series):
            minutes=8*60+45*i
            values=list(baseline)
            samples=[]
            for j in range(42):
                values=[max(b-1.6,min(b+1.6,x+rng.choice([-.3,-.2,-.1,0,.1,.2,.3])))
                        for b,x in zip(baseline,values)]
                samples.append('%02d:%02d:%02d'%((minutes+j//2)//60,(minutes+j//2)%60,30*(j%2))
                               +','+','.join(f'{v:.1f}' for v in values))
            question=['Can you file the raw readings for the maintenance review?',
                      'Please retain the six channels in logger order for the next inspection.',
                      'Could you check the sampling interval and keep the original trace?'][i]
            response=['Filed below in channel order. The logger used a 30-second interval.',
                      'Here is the trace as exported, with one sample every 30 seconds.',
                      'The timestamps are 30 seconds apart. I kept all six channels.'][i]
            text=f'{team}: {question} This is the {device} log.\nAssistant: {response}\n{measure}\nlocal_time,A,B,C,D,E,F\n'+'\n'.join(samples)
            records.append(dict(tid=tid,id=f'T{12+i}',session=3,role='LOG',text=text))
    return records


if __name__=='__main__':
    target=Path(__file__).resolve().parents[3]/'tests/fixtures/g124a/supplement-b1.jsonl'
    target.write_bytes(b''.join(json.dumps(x,separators=(',',':')).encode()+b'\n' for x in extend()))
