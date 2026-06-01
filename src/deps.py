from fastapi import Depends, HTTPException
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
import jwt
from src.utils import SECRET_KEY, ALGORITHM
from src.model import User

# 创建一个全局的 Bearer Token 安全守卫
security = HTTPBearer()


async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    """
    全局安全守卫 (升级版)
    """
    # HTTPBearer 非常聪明，它会自动帮你把前面的 "Bearer " 剥离掉，只留下纯 Token
    token = credentials.credentials

    try:
        # 解析令牌
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        user_id = payload.get("user_id")

        # 去数据库核实这个用户是否存在
        user = await User.get_or_none(id=user_id)
        if not user:
            raise HTTPException(status_code=401, detail="用户不存在，可能已被注销")
        return user

    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=401, detail="Token 已过期，请重新登录")
    except jwt.PyJWTError:
        raise HTTPException(status_code=401, detail="无效的 Token")