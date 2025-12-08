from fastapi import FastAPI, Depends, HTTPException, status, Header, Query
from sqlalchemy import create_engine, Column, Integer, String, Float, DateTime, ForeignKey, CheckConstraint, \
    func  # Додано func
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker, Session, relationship
from pydantic import BaseModel, Field, EmailStr
from datetime import datetime
import secrets
from typing import Optional, List

# ========== 1. НАЛАШТУВАННЯ БАЗИ ДАНИХ ==========
DATABASE_URL = "sqlite:///./water_monitoring.db"

engine = create_engine(
    DATABASE_URL,
    connect_args={"check_same_thread": False}
)

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()


# ========== 2. МОДЕЛІ БАЗИ ДАНИХ (ORM) ==========
class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    username = Column(String(50), unique=True, nullable=False)
    email = Column(String(100), unique=True, nullable=False)
    password_hash = Column(String(255), nullable=False)
    role = Column(String(20), default="user")  # admin, operator, user
    phone = Column(String(20))
    created_at = Column(DateTime, default=datetime.utcnow)

    devices = relationship("Device", back_populates="owner")
    thresholds = relationship("Threshold", back_populates="creator")


class Zone(Base):
    __tablename__ = "zones"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False)
    zone_type = Column(String(50))  # water_supply, reservoir, river, lake, household
    location = Column(String(255))
    description = Column(String(500))
    created_at = Column(DateTime, default=datetime.utcnow)

    devices = relationship("Device", back_populates="zone")


class Device(Base):
    __tablename__ = "devices"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False)
    api_key = Column(String(100), unique=True, nullable=False)
    location = Column(String(255))
    device_type = Column(String(50))
    status = Column(String(20), default="active")  # active, inactive, maintenance
    user_id = Column(Integer, ForeignKey("users.id"))
    zone_id = Column(Integer, ForeignKey("zones.id"))
    created_at = Column(DateTime, default=datetime.utcnow)

    owner = relationship("User", back_populates="devices")
    zone = relationship("Zone", back_populates="devices")
    measurements = relationship("Measurement", back_populates="device")
    alerts = relationship("Alert", back_populates="device")


class Measurement(Base):
    __tablename__ = "measurements"
    __table_args__ = (
        CheckConstraint('ph >= 0 AND ph <= 14', name='check_ph_range'),
        CheckConstraint('temperature >= -50 AND temperature <= 100', name='check_temp_range'),
    )

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"))
    recorded_at = Column(DateTime, default=datetime.utcnow)
    ph = Column(Float)  # Водневий показник (0-14)
    temperature = Column(Float)  # Температура (°C)
    turbidity = Column(Float)  # Мутність (NTU)
    oxygen = Column(Float)  # Кисень (mg/L)
    nitrates = Column(Float)  # Нітрати (mg/L)
    water_quality_index = Column(Float)  # Загальний індекс якості

    device = relationship("Device", back_populates="measurements")
    alert = relationship("Alert", back_populates="measurement", uselist=False)


class Threshold(Base):
    __tablename__ = "thresholds"

    id = Column(Integer, primary_key=True, index=True)
    parameter = Column(String(50), nullable=False)  # ph, temperature, etc.
    min_value = Column(Float)
    max_value = Column(Float)
    severity = Column(String(20), default="warning")  # info, warning, critical
    description = Column(String(255))
    created_by = Column(Integer, ForeignKey("users.id"))
    created_at = Column(DateTime, default=datetime.utcnow)

    creator = relationship("User", back_populates="thresholds")


class Alert(Base):
    __tablename__ = "alerts"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"))
    measurement_id = Column(Integer, ForeignKey("measurements.id"))
    parameter = Column(String(50))
    value = Column(Float)
    message = Column(String(255))
    severity = Column(String(20))
    status = Column(String(20), default="active")  # active, resolved, acknowledged
    resolved_at = Column(DateTime)
    created_at = Column(DateTime, default=datetime.utcnow)

    device = relationship("Device", back_populates="alerts")
    measurement = relationship("Measurement", back_populates="alert")


# Створюємо таблиці в БД
Base.metadata.create_all(bind=engine)


# ========== 3. PYDANTIC СХЕМИ (для Swagger) ==========
class UserCreate(BaseModel):
    username: str = Field(..., min_length=3, max_length=50)
    email: EmailStr
    password: str = Field(..., min_length=6)
    role: Optional[str] = "user"
    phone: Optional[str] = None


class UserResponse(BaseModel):
    id: int
    username: str
    email: EmailStr
    role: str
    created_at: datetime

    class Config:
        from_attributes = True


class ZoneCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    zone_type: str = Field(..., description="water_supply, reservoir, river, lake, household")
    location: Optional[str] = None
    description: Optional[str] = None


class ZoneResponse(BaseModel):
    id: int
    name: str
    zone_type: str
    location: Optional[str]
    description: Optional[str]
    created_at: datetime

    class Config:
        from_attributes = True


class DeviceCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=100)
    location: Optional[str] = None
    device_type: Optional[str] = None
    zone_id: Optional[int] = None


class DeviceResponse(BaseModel):
    id: int
    name: str
    api_key: str
    location: Optional[str]
    device_type: Optional[str]
    status: str
    user_id: int
    zone_id: Optional[int]
    created_at: datetime

    class Config:
        from_attributes = True


class MeasurementCreate(BaseModel):
    ph: Optional[float] = Field(None, ge=0, le=14, description="pH value (0-14)")
    temperature: Optional[float] = Field(None, ge=-50, le=100, description="Temperature in °C")
    turbidity: Optional[float] = Field(None, ge=0, description="Turbidity in NTU")
    oxygen: Optional[float] = Field(None, ge=0, description="Oxygen in mg/L")
    nitrates: Optional[float] = Field(None, ge=0, description="Nitrates in mg/L")


class MeasurementResponse(BaseModel):
    id: int
    device_id: int
    recorded_at: datetime
    ph: Optional[float]
    temperature: Optional[float]
    turbidity: Optional[float]
    oxygen: Optional[float]
    nitrates: Optional[float]
    water_quality_index: Optional[float]

    class Config:
        from_attributes = True


class ThresholdCreate(BaseModel):
    parameter: str = Field(..., description="ph, temperature, turbidity, oxygen, nitrates")
    min_value: Optional[float] = None
    max_value: Optional[float] = None
    severity: str = Field("warning", description="info, warning, critical")
    description: Optional[str] = None


class ThresholdResponse(BaseModel):
    id: int
    parameter: str
    min_value: Optional[float]
    max_value: Optional[float]
    severity: str
    created_at: datetime

    class Config:
        from_attributes = True


class AlertResponse(BaseModel):
    id: int
    device_id: int
    parameter: str
    value: float
    message: str
    severity: str
    status: str
    created_at: datetime

    class Config:
        from_attributes = True


class StatsResponse(BaseModel):
    total_devices: int
    total_measurements: int
    active_alerts: int
    avg_water_quality: Optional[float]


# ========== 4. FASTAPI ДОДАТОК ==========
app = FastAPI(
    title="Water Quality Monitoring API",
    description="REST API для системи моніторингу якості води",
    version="1.0.0",
    docs_url="/docs",
    redoc_url="/redoc"
)


# Залежність для отримання сесії БД
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


# ========== 5. ДОПОМІЖНІ ФУНКЦІЇ ==========
def generate_api_key() -> str:
    """Генерує унікальний API ключ для пристрою"""
    return secrets.token_urlsafe(32)


def calculate_water_quality_index(measurement: dict) -> float:
    """Розраховує індекс якості води (WQI)"""
    wqi = 100
    if measurement.get('ph'):
        wqi -= abs(7.0 - measurement['ph']) * 5
    if measurement.get('temperature'):
        wqi -= max(0, measurement['temperature'] - 20) * 0.5
    if measurement.get('nitrates'):
        wqi -= min(measurement['nitrates'] * 2, 30)
    return max(0, min(100, wqi))


# ========== 6. API ЕНДПОІНТИ ==========

@app.get("/", tags=["Root"])
async def root():
    return {
        "message": "Water Quality Monitoring System API",
        "docs": "/docs",
        "version": "1.0.0"
    }


@app.post("/api/users/", response_model=UserResponse, tags=["Users"], status_code=201)
async def create_user(user: UserCreate, db: Session = Depends(get_db)):
    db_user = db.query(User).filter(
        (User.username == user.username) | (User.email == user.email)
    ).first()

    if db_user:
        raise HTTPException(
            status_code=400,
            detail="Користувач з таким іменем або email вже існує"
        )

    db_user = User(
        username=user.username,
        email=user.email,
        password_hash=user.password,
        role=user.role,
        phone=user.phone
    )

    db.add(db_user)
    db.commit()
    db.refresh(db_user)
    return db_user


@app.get("/api/users/", response_model=List[UserResponse], tags=["Users"])
async def get_users(
        skip: int = Query(0, ge=0),
        limit: int = Query(100, ge=1, le=100),
        db: Session = Depends(get_db)
):
    users = db.query(User).offset(skip).limit(limit).all()
    return users


@app.post("/api/zones/", response_model=ZoneResponse, tags=["Zones"], status_code=201)
async def create_zone(zone: ZoneCreate, db: Session = Depends(get_db)):
    db_zone = Zone(
        name=zone.name,
        zone_type=zone.zone_type,
        location=zone.location,
        description=zone.description
    )

    db.add(db_zone)
    db.commit()
    db.refresh(db_zone)
    return db_zone


@app.get("/api/zones/", response_model=List[ZoneResponse], tags=["Zones"])
async def get_zones(
        skip: int = Query(0, ge=0),
        limit: int = Query(100, ge=1, le=100),
        db: Session = Depends(get_db)
):
    zones = db.query(Zone).offset(skip).limit(limit).all()
    return zones


@app.post("/api/devices/", response_model=DeviceResponse, tags=["Devices"], status_code=201)
async def create_device(
        device: DeviceCreate,
        user_id: int = Query(..., description="ID користувача-власника"),
        db: Session = Depends(get_db)
):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="Користувача не знайдено")

    if device.zone_id:
        zone = db.query(Zone).filter(Zone.id == device.zone_id).first()
        if not zone:
            raise HTTPException(status_code=404, detail="Зону не знайдено")

    api_key = generate_api_key()
    db_device = Device(
        name=device.name,
        api_key=api_key,
        location=device.location,
        device_type=device.device_type,
        user_id=user_id,
        zone_id=device.zone_id
    )

    db.add(db_device)
    db.commit()
    db.refresh(db_device)
    return db_device


@app.get("/api/devices/", response_model=List[DeviceResponse], tags=["Devices"])
async def get_devices(
        user_id: Optional[int] = Query(None, description="Фільтр по власнику"),
        zone_id: Optional[int] = Query(None, description="Фільтр по зоні"),
        status: Optional[str] = Query(None, description="Фільтр по статусу"),
        skip: int = Query(0, ge=0),
        limit: int = Query(100, ge=1, le=100),
        db: Session = Depends(get_db)
):
    query = db.query(Device)

    if user_id:
        query = query.filter(Device.user_id == user_id)
    if zone_id:
        query = query.filter(Device.zone_id == zone_id)
    if status:
        query = query.filter(Device.status == status)

    devices = query.offset(skip).limit(limit).all()
    return devices


@app.post("/api/iot/measurements/", response_model=MeasurementResponse, tags=["IoT Measurements"], status_code=201)
async def create_measurement_iot(
        measurement: MeasurementCreate,
        api_key: str = Header(..., alias="X-API-Key", description="API ключ пристрою"),
        db: Session = Depends(get_db)
):
    device = db.query(Device).filter(
        Device.api_key == api_key,
        Device.status == "active"
    ).first()

    if not device:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Невірний або неактивний API ключ"
        )

    wqi = calculate_water_quality_index(measurement.dict())

    db_measurement = Measurement(
        device_id=device.id,
        ph=measurement.ph,
        temperature=measurement.temperature,
        turbidity=measurement.turbidity,
        oxygen=measurement.oxygen,
        nitrates=measurement.nitrates,
        water_quality_index=wqi
    )

    db.add(db_measurement)
    db.commit()
    db.refresh(db_measurement)

    await check_thresholds(db, db_measurement)
    return db_measurement


@app.get("/api/devices/{device_id}/measurements/", response_model=List[MeasurementResponse], tags=["Measurements"])
async def get_device_measurements(
        device_id: int,
        start_date: Optional[datetime] = Query(None, description="Початкова дата"),
        end_date: Optional[datetime] = Query(None, description="Кінцева дата"),
        limit: int = Query(100, ge=1, le=1000),
        db: Session = Depends(get_db)
):
    query = db.query(Measurement).filter(Measurement.device_id == device_id)

    if start_date:
        query = query.filter(Measurement.recorded_at >= start_date)
    if end_date:
        query = query.filter(Measurement.recorded_at <= end_date)

    measurements = query.order_by(Measurement.recorded_at.desc()).limit(limit).all()

    if not measurements:
        raise HTTPException(status_code=404, detail="Вимірювання не знайдено")

    return measurements


@app.post("/api/thresholds/", response_model=ThresholdResponse, tags=["Thresholds"], status_code=201)
async def create_threshold(
        threshold: ThresholdCreate,
        user_id: int = Query(..., description="ID користувача, який створює"),
        db: Session = Depends(get_db)
):
    user = db.query(User).filter(User.id == user_id).first()
    if not user:
        raise HTTPException(status_code=404, detail="Користувача не знайдено")

    db_threshold = Threshold(
        parameter=threshold.parameter,
        min_value=threshold.min_value,
        max_value=threshold.max_value,
        severity=threshold.severity,
        description=threshold.description,
        created_by=user_id
    )

    db.add(db_threshold)
    db.commit()
    db.refresh(db_threshold)
    return db_threshold


@app.get("/api/thresholds/", response_model=List[ThresholdResponse], tags=["Thresholds"])
async def get_thresholds(
        parameter: Optional[str] = Query(None, description="Фільтр по параметру"),
        db: Session = Depends(get_db)
):
    query = db.query(Threshold)

    if parameter:
        query = query.filter(Threshold.parameter == parameter)

    thresholds = query.order_by(Threshold.parameter).all()
    return thresholds


@app.get("/api/alerts/", response_model=List[AlertResponse], tags=["Alerts"])
async def get_alerts(
        device_id: Optional[int] = Query(None, description="Фільтр по пристрою"),
        zone_id: Optional[int] = Query(None, description="Фільтр по зоні"),
        status: Optional[str] = Query("active", description="Фільтр по статусу"),
        severity: Optional[str] = Query(None, description="Фільтр по серйозності"),
        db: Session = Depends(get_db)
):
    query = db.query(Alert)

    if device_id:
        query = query.filter(Alert.device_id == device_id)
    if zone_id:
        query = query.join(Device).filter(Device.zone_id == zone_id)
    if status:
        query = query.filter(Alert.status == status)
    if severity:
        query = query.filter(Alert.severity == severity)

    alerts = query.order_by(Alert.created_at.desc()).all()
    return alerts


@app.patch("/api/alerts/{alert_id}/resolve/", tags=["Alerts"])
async def resolve_alert(alert_id: int, db: Session = Depends(get_db)):
    alert = db.query(Alert).filter(Alert.id == alert_id).first()

    if not alert:
        raise HTTPException(status_code=404, detail="Сповіщення не знайдено")

    if alert.status == "resolved":
        return {"message": "Сповіщення вже вирішено"}

    alert.status = "resolved"
    alert.resolved_at = datetime.utcnow()

    db.commit()
    return {"message": "Сповіщення позначено як вирішене", "alert_id": alert_id}


@app.get("/api/stats/", response_model=StatsResponse, tags=["Statistics"])
async def get_statistics(
        user_id: Optional[int] = Query(None, description="ID користувача для фільтра"),
        zone_id: Optional[int] = Query(None, description="ID зони для фільтра"),
        db: Session = Depends(get_db)
):
    """
    Отримати статистику системи
    """
    try:
        # Підрахунок пристроїв
        device_query = db.query(Device)
        if user_id is not None:
            device_query = device_query.filter(Device.user_id == user_id)
        if zone_id is not None:
            device_query = device_query.filter(Device.zone_id == zone_id)
        total_devices = device_query.count()

        # Підрахунок вимірювань
        measurement_query = db.query(Measurement)
        if user_id is not None or zone_id is not None:
            measurement_query = measurement_query.join(Device)
            if user_id is not None:
                measurement_query = measurement_query.filter(Device.user_id == user_id)
            if zone_id is not None:
                measurement_query = measurement_query.filter(Device.zone_id == zone_id)
        total_measurements = measurement_query.count()

        # Підрахунок активних сповіщень
        alert_query = db.query(Alert).filter(Alert.status == "active")
        if user_id is not None or zone_id is not None:
            alert_query = alert_query.join(Device)
            if user_id is not None:
                alert_query = alert_query.filter(Device.user_id == user_id)
            if zone_id is not None:
                alert_query = alert_query.filter(Device.zone_id == zone_id)
        active_alerts = alert_query.count()

        # Середній індекс якості води
        wqi_query = db.query(func.avg(Measurement.water_quality_index))  # Змінено db.func.avg на func.avg
        if user_id is not None or zone_id is not None:
            wqi_query = wqi_query.join(Device)
            if user_id is not None:
                wqi_query = wqi_query.filter(Device.user_id == user_id)
            if zone_id is not None:
                wqi_query = wqi_query.filter(Device.zone_id == zone_id)

        avg_wqi_result = wqi_query.scalar()
        avg_water_quality = round(avg_wqi_result, 2) if avg_wqi_result is not None else None

        return StatsResponse(
            total_devices=total_devices,
            total_measurements=total_measurements,
            active_alerts=active_alerts,
            avg_water_quality=avg_water_quality
        )

    except Exception as e:
        raise HTTPException(
            status_code=500,
            detail=f"Помилка при отриманні статистики: {str(e)}"
        )


async def check_thresholds(db: Session, measurement: Measurement):
    thresholds = db.query(Threshold).filter(Threshold.parameter.in_([
        "ph", "temperature", "turbidity", "oxygen", "nitrates"
    ])).all()

    measurement_dict = {
        "ph": measurement.ph,
        "temperature": measurement.temperature,
        "turbidity": measurement.turbidity,
        "oxygen": measurement.oxygen,
        "nitrates": measurement.nitrates
    }

    for threshold in thresholds:
        value = measurement_dict.get(threshold.parameter)
        if value is None:
            continue

        message = None

        if threshold.min_value is not None and value < threshold.min_value:
            message = f"{threshold.parameter} ({value}) нижче мінімального порогу ({threshold.min_value})"
        elif threshold.max_value is not None and value > threshold.max_value:
            message = f"{threshold.parameter} ({value}) вище максимального порогу ({threshold.max_value})"

        if message:
            alert = Alert(
                device_id=measurement.device_id,
                measurement_id=measurement.id,
                parameter=threshold.parameter,
                value=value,
                message=message,
                severity=threshold.severity,
                status="active"
            )
            db.add(alert)

    db.commit()


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)