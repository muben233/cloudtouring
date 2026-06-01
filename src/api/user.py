from fastapi import APIRouter, HTTPException, Depends, UploadFile, File
from pydantic import BaseModel, Field
from src.schemas import UserRegister, UserLogin
from src.model import User
from src.utils import get_password_hash, verify_password, create_access_token
from src.deps import get_current_user
import os
import uuid

router = APIRouter(prefix="/user", tags=["用户中心"])

AVATAR_DIR = os.path.join(os.path.dirname(__file__), "..", "..", "uploads", "avatars")
os.makedirs(AVATAR_DIR, exist_ok=True)


@router.post("/register", summary="用户注册接口")
async def register(user_in: UserRegister):
    if await User.filter(username=user_in.username).exists():
        raise HTTPException(status_code=400, detail="这个用户名已经被注册啦，换一个吧！")
    hashed_pwd = get_password_hash(user_in.password)
    new_user = await User.create(username=user_in.username, password=hashed_pwd)
    return {
        "code": 200,
        "message": "注册成功！欢迎来到景胜云游！",
        "data": {"user_id": new_user.id, "username": new_user.username}
    }


@router.post("/login", summary="用户登录接口 (JWT)")
async def login(user_in: UserLogin):
    user = await User.filter(username=user_in.username).first()
    if not user:
        raise HTTPException(status_code=404, detail="用户名不存在！")
    if not verify_password(user_in.password, user.password):
        raise HTTPException(status_code=401, detail="密码错误！")
    access_token = create_access_token(data={"sub": user.username, "user_id": user.id})
    return {
        "code": 200,
        "message": "登录成功！",
        "data": {
            "access_token": access_token,
            "token_type": "bearer",
            "user_info": {"id": user.id, "username": user.username, "avatar": user.avatar}
        }
    }


@router.get("/me", summary="获取当前用户完整信息")
async def get_me(current_user: User = Depends(get_current_user)):
    return {
        "code": 200,
        "data": {
            "id": current_user.id,
            "username": current_user.username,
            "avatar": current_user.avatar,
            "download_folder": current_user.download_folder,
            "created_at": current_user.created_at.strftime("%Y-%m-%d")
        }
    }


@router.put("/profile", summary="修改用户资料（昵称）")
async def update_profile(
    username: str,
    current_user: User = Depends(get_current_user)
):
    if await User.filter(username=username).exclude(id=current_user.id).exists():
        raise HTTPException(status_code=400, detail="该昵称已被占用")
    current_user.username = username
    await current_user.save()
    return {"code": 200, "message": "昵称修改成功", "data": {"username": username}}


class ChangePasswordRequest(BaseModel):
    old_password: str = Field(..., min_length=1)
    new_password: str = Field(..., min_length=4, max_length=128)


@router.post("/change_password", summary="修改密码")
async def change_password(
    body: ChangePasswordRequest,
    current_user: User = Depends(get_current_user)
):
    if not verify_password(body.old_password, current_user.password):
        raise HTTPException(status_code=400, detail="原密码错误")
    if body.old_password == body.new_password:
        raise HTTPException(status_code=400, detail="新密码不能与原密码相同")
    current_user.password = get_password_hash(body.new_password)
    await current_user.save()
    return {"code": 200, "message": "密码修改成功，请重新登录"}


@router.put("/download_folder", summary="设置导出文件下载路径")
async def set_download_folder(
    folder: str,
    current_user: User = Depends(get_current_user)
):
    current_user.download_folder = folder.strip()
    await current_user.save()
    return {"code": 200, "message": "下载路径已更新", "data": {"download_folder": folder.strip()}}


@router.post("/upload_avatar", summary="上传用户头像")
async def upload_avatar(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user)
):
    ext = file.filename.split(".")[-1] if "." in (file.filename or "") else "png"
    filename = f"{current_user.id}_{uuid.uuid4().hex[:8]}.{ext}"
    filepath = os.path.join(AVATAR_DIR, filename)
    content = await file.read()
    with open(filepath, "wb") as f:
        f.write(content)
    avatar_url = f"/uploads/avatars/{filename}"
    current_user.avatar = avatar_url
    await current_user.save()
    return {"code": 200, "message": "头像上传成功", "data": {"avatar": avatar_url}}
