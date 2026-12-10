"""OpenCV Zoo の SFace (face_recognition_sface_2021dec.onnx) を、アプリに同梱する Core ML のモデル (SyashinDeFurikaeru/Models/SFace.mlpackage) に変換する。

出どころ・ライセンス・確かめた sha256 は assets/CREDITS.md「顔のモデル」が正。
動かした版: Python 3.12・torch 2.7.0・onnx 1.23.2・onnx2torch 1.5.15・coremltools 9.0 (coremltools 9.0 が対応する torch の版に合わせた)。

使い方: python convert-sface-to-coreml.py <ONNX のパス> <出力の .mlpackage のパス>
"""

import hashlib
import sys

import coremltools as ct
import onnx
import torch
from onnx2torch import convert

# 配布元 (OpenCV Zoo の GitHub と Hugging Face) から 2026-12-10 に取り直して同じだった値。違うファイルを変換しないために確かめる
ONNX_SHA256 = "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79"


def main(onnx_path: str, output_path: str) -> None:
    """onnx_path の SFace を fp16 の mlprogram に変換し、出どころとライセンスを書き込んで output_path に保存する。sha256 が違う時は止める"""
    with open(onnx_path, "rb") as file:
        digest = hashlib.sha256(file.read()).hexdigest()
    if digest != ONNX_SHA256:
        sys.exit(f"sha256 が違う: {digest}")
    with torch.no_grad():
        # 112 × 112・値は 0〜255: SFace が受け取る向きを揃えた顔の大きさと値の幅 (OpenCV の FaceRecognizerSF と同じ)
        traced = torch.jit.trace(convert(onnx.load(onnx_path)).eval(), torch.rand(1, 3, 112, 112) * 255)
    model = ct.convert(
        traced,
        inputs=[ct.TensorType(name="input", shape=(1, 3, 112, 112))],
        outputs=[ct.TensorType(name="feature")],
        convert_to="mlprogram",
        # fp16: fp32 と同じ顔を同じ人に束ね (issue #47 の実測)、大きさが半分になるため
        compute_precision=ct.precision.FLOAT16,
        # iOS 17: mlprogram の fp16 を受け付ける版で、アプリの対象 (iOS 27) より古い
        minimum_deployment_target=ct.target.iOS17,
    )
    model.author = "Yaoyao Zhong, Weihong Deng (SFace). Weights: OpenCV Zoo face_recognition_sface_2021dec.onnx"
    model.license = "Apache License 2.0"
    model.short_description = "SFace face recognition (MobileFaceNet). Input: aligned 112x112 RGB face, values 0-255. Output: 128-d feature; compare with cosine similarity."
    model.version = "face_recognition_sface_2021dec, converted with onnx2torch and coremltools 9.0 (fp16)"
    model.save(output_path)


if __name__ == "__main__":
    main(*sys.argv[1:3])
