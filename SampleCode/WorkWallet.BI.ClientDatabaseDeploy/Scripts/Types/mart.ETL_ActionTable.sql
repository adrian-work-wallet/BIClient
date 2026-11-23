DROP TYPE IF EXISTS mart.ETL_ActionTable;
GO

CREATE TYPE mart.ETL_ActionTable AS TABLE
(
    ActionId uniqueidentifier NOT NULL
    ,ActionTypeCode int NOT NULL
    ,TargetId uniqueidentifier NOT NULL
    ,TargetReference nvarchar(128) NOT NULL
    ,Title nvarchar(100) NOT NULL
    ,[Description] nvarchar(max) NOT NULL
    ,AssignedTo nvarchar(100) NOT NULL
    ,AssignedToEmail nvarchar(256) NOT NULL
    ,PriorityCode int NOT NULL
    ,DueOn date NOT NULL
    ,OriginalDueOn date NOT NULL
    ,ActionStatusCode int NOT NULL
    ,Deleted bit NOT NULL -- DEPRECATED: historically true if either actually deleted or orphaned; use IsDeleted/IsOrphaned instead
    ,IsDeleted bit NOT NULL
    ,IsOrphaned bit NOT NULL
    ,CreatedOn datetimeoffset(7) NOT NULL
    ,WalletId uniqueidentifier NOT NULL
    ,InspectionId uniqueidentifier NULL -- allow NULLs; Audits: the AuditId, Assets: the asset inspection that originally raised the observation
    ,ObservationId uniqueidentifier NULL -- allow NULLs; Assets only: the asset observation/defect the action belongs to
    ,WorkflowComponentId uniqueidentifier NULL -- allow NULLs; the workflow component (question) the action was raised from
    ,WorkflowComponentTypeCode int NULL -- allow NULLs (null whenever WorkflowComponentId is null)
    ,PRIMARY KEY (CreatedOn, ActionId, ActionTypeCode) -- putting CreatedOn first to order the data load
);
GO