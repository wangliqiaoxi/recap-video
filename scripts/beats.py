from pathlib import Path
import numpy as np
import subprocess
import wave

def detect(p,music):
    wav=p/'cache'/'music.wav'
    wav.unlink(missing_ok=True)
    subprocess.run(['afconvert',music,wav,'-f','WAVE','-d','LEI16@22050','-c','1'],check=True)
    with wave.open(str(wav)) as source:
        rate=source.getframerate()
        x=np.frombuffer(source.readframes(source.getnframes()),'<i2')/32768.
    wav.unlink()
    if len(x)<rate*4:raise SystemExit('音乐不足四秒，请使用更长片段')
    hop=110
    windows=np.lib.stride_tricks.sliding_window_view(x,1024)[::hop]
    bands=np.vstack([abs(np.fft.rfft(a*np.hanning(1024),axis=1)[:,:96]) for a in np.array_split(windows,1+len(windows)//1024)])
    low=np.maximum(np.diff(bands[:,1:7],axis=0),0).sum(axis=1)
    flux=np.maximum(np.diff(np.log1p(bands*5),axis=0),0).sum(axis=1)
    pulse=low/(low.std()+1e-8)+0.4*flux/(flux.std()+1e-8)
    t=(np.arange(len(pulse))*hop+512)/rate
    z=pulse-pulse.mean()
    cor=np.fft.irfft(abs(np.fft.rfft(z,2*len(z)))**2)
    period=max(range(66,162),key=lambda k:cor[k]+0.45*cor[2*k]+0.2*cor[4*k])
    lag=max(range(period*8-6,period*8+7),key=lambda k:cor[k])
    step=lag*hop/(8*rate)
    peaks=np.where((pulse>np.roll(pulse,1))&(pulse>np.roll(pulse,-1))&(pulse>np.percentile(pulse,92)))[0]
    if not len(peaks):raise SystemExit('未检测到明显节拍，使用手动 BPM 和原曲第一拍位置')
    phase=np.angle((pulse[peaks]*np.exp(2j*np.pi*t[peaks]/step)).sum())%(2*np.pi)*step/(2*np.pi)
    print('估计 BPM',round(60/step,3),'节拍相位',round(phase,3),'秒，相关度',round(cor[period]/cor[0],2))
    return {'music':str(music),'duration':len(x)/rate,'bpm':60/step,'anchor':float(phase),'peaks':t[peaks].round(5).tolist()}

def grid(edit,data,count):
    period=60/edit['bpm']
    start=edit['offset']
    peaks=np.asarray(data.get('peaks',[]))
    beats=[0]
    for j in range(1,count+1):
        t=start+j*period
        if peaks.size and edit['snap']:
            pick=peaks[abs(peaks-t).argmin()]
            if abs(pick-t)<.04:t=pick
        beats.append(round((t-start)*30)/30)
    return beats
