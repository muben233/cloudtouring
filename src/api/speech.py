import os
import json
import tempfile
import wave
from fastapi import APIRouter, UploadFile, File

router = APIRouter(prefix="/speech", tags=["语音识别"])

MODEL_DIR = os.path.join(os.path.dirname(__file__), "..", "..", "models", "vosk-model-small-cn-0.22")
_model = None


def get_model():
    global _model
    if _model is None:
        if not os.path.exists(MODEL_DIR):
            raise RuntimeError(f"Vosk 中文语音模型未找到: {MODEL_DIR}")
        from vosk import Model
        _model = Model(MODEL_DIR)
    return _model


@router.post("/recognize", summary="语音识别 - 上传WAV音频返回文字")
async def recognize_speech(file: UploadFile = File(...)):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        content = await file.read()
        tmp.write(content)
        tmp_path = tmp.name

    try:
        model = get_model()
        wf = wave.open(tmp_path, "rb")

        if wf.getnchannels() != 1 or wf.getsampwidth() != 2:
            wf.close()
            os.unlink(tmp_path)
            return {"code": 400, "message": "音频格式不正确，需要单声道 16bit PCM WAV"}

        from vosk import KaldiRecognizer
        rec = KaldiRecognizer(model, wf.getframerate())
        rec.SetWords(True)

        result_text = ""
        while True:
            data = wf.readframes(4000)
            if len(data) == 0:
                break
            if rec.AcceptWaveform(data):
                res = json.loads(rec.Result())
                result_text += res.get("text", "")

        final = json.loads(rec.FinalResult())
        result_text += final.get("text", "")

        wf.close()
        os.unlink(tmp_path)

        return {"code": 200, "data": {"text": result_text.strip()}}
    except RuntimeError as e:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        return {"code": 503, "message": str(e)}
    except Exception as e:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        return {"code": 500, "message": f"语音识别失败: {e}"}
